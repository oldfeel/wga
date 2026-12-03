package httpapi

import (
	"encoding/json"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

type snapshotPayload struct {
	SchemaVersion int             `json:"schema_version"`
	AddonVersion  string          `json:"addon_version"`
	ClientVersion *string         `json:"client_version"`
	CapturedAt    flexTime        `json:"captured_at"`
	Character     snapshotChar    `json:"character"`
	Guild         *snapshotGuild  `json:"guild"`
	Equipment     json.RawMessage `json:"equipment"`
	Talents       json.RawMessage `json:"talents"`
	Lockouts      json.RawMessage `json:"lockouts"`
	Professions   json.RawMessage `json:"professions"`
	Availability  *string         `json:"availability_note"`
}

type snapshotChar struct {
	Name      string   `json:"name"`
	Realm     string   `json:"realm"`
	Race      string   `json:"race"`
	Class     string   `json:"class"`
	Spec      string   `json:"spec"`
	Level     int      `json:"level"`
	ItemLevel *float64 `json:"item_level"`
}

type snapshotGuild struct {
	Name      string `json:"name"`
	Flavor    string `json:"flavor"`
	RegionKey string `json:"region_key"`
	RealmName string `json:"realm_name"`
	IsLeader  bool   `json:"is_leader"`
}

// flexTime accepts RFC3339 and addon timestamps without timezone.
type flexTime struct{ time.Time }

func parseCapturedAt(s string) (time.Time, bool) {
	s = strings.TrimSpace(s)
	if s == "" {
		return time.Time{}, false
	}
	layouts := []string{
		time.RFC3339Nano,
		time.RFC3339,
		"2006-01-02T15:04:05",
		"2006-01-02 15:04:05",
	}
	for _, layout := range layouts {
		if t, err := time.Parse(layout, s); err == nil {
			if layout == "2006-01-02T15:04:05" || layout == "2006-01-02 15:04:05" {
				t = time.Date(
					t.Year(), t.Month(), t.Day(),
					t.Hour(), t.Minute(), t.Second(), t.Nanosecond(),
					time.UTC,
				)
			}
			return t, true
		}
	}
	return time.Time{}, false
}

func (t *flexTime) UnmarshalJSON(b []byte) error {
	if string(b) == "null" || len(b) == 0 {
		t.Time = time.Time{}
		return nil
	}
	var s string
	if err := json.Unmarshal(b, &s); err != nil {
		return err
	}
	if parsed, ok := parseCapturedAt(s); ok {
		t.Time = parsed
		return nil
	}
	return &time.ParseError{Layout: "RFC3339", Value: s, Message: "unsupported captured_at"}
}

func (t flexTime) MarshalJSON() ([]byte, error) {
	if t.Time.IsZero() {
		return []byte("null"), nil
	}
	return json.Marshal(t.Time.UTC().Format(time.RFC3339))
}

func (s *Server) handleUploadSnapshotOpen(w http.ResponseWriter, r *http.Request) {
	s.ingestSnapshot(w, r, nil)
}

func (s *Server) handleUploadSnapshot(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	s.ingestSnapshot(w, r, &gid)
}

// resolveGuildForUpload：按快照公会身份查找或创建壳公会（可无成员、可匿名）。
// 同 flavor+realm+name 会跨规则集兜底，优先精确规则集，其次已有非 UNKNOWN 公会，避免再造重复壳。
func (s *Server) resolveGuildForUpload(r *http.Request, payload *snapshotPayload, charRealm string) (uuid.UUID, error) {
	gName, flavor, region, realm := "", "forever", "UNKNOWN", strings.TrimSpace(charRealm)
	if payload.Guild != nil {
		gName = strings.TrimSpace(payload.Guild.Name)
		if v := strings.TrimSpace(payload.Guild.Flavor); v != "" {
			flavor = v
		}
		if v := strings.TrimSpace(payload.Guild.RegionKey); v != "" {
			region = v
		}
		if v := strings.TrimSpace(payload.Guild.RealmName); v != "" {
			realm = v
		}
	}
	if gName == "" || realm == "" {
		return uuid.Nil, errGuildIdentity
	}

	tx, err := s.pool.Begin(r.Context())
	if err != nil {
		return uuid.Nil, err
	}
	defer tx.Rollback(r.Context())

	var gid uuid.UUID
	err = tx.QueryRow(r.Context(), `
		SELECT g.id
		FROM guilds g
		JOIN servers s ON s.id = g.server_id
		WHERE lower(btrim(s.flavor)) = lower(btrim($1))
		  AND lower(btrim(s.realm_name)) = lower(btrim($2))
		  AND lower(btrim(g.name)) = lower(btrim($3))
		ORDER BY
		  CASE
		    WHEN lower(btrim(s.region_key)) = lower(btrim($4)) THEN 0
		    WHEN upper(btrim(s.region_key)) <> 'UNKNOWN' THEN 1
		    ELSE 2
		  END,
		  (SELECT COUNT(*) FROM guild_members gm WHERE gm.guild_id = g.id) DESC,
		  g.created_at
		LIMIT 1`,
		flavor, realm, gName, region,
	).Scan(&gid)
	if err == nil {
		if err := tx.Commit(r.Context()); err != nil {
			return uuid.Nil, err
		}
		return gid, nil
	}
	if err != pgx.ErrNoRows {
		return uuid.Nil, err
	}

	// 没有任何同名公会：在目标规则集下建壳（UNKNOWN 也允许，供匿名上传）
	sid, err := s.upsertServer(r, tx, flavor, region, realm)
	if err != nil {
		return uuid.Nil, err
	}
	invite, err := randomInvite()
	if err != nil {
		return uuid.Nil, err
	}
	var createdBy any
	if uid := userIDFrom(r.Context()); uid != uuid.Nil {
		createdBy = uid
	}
	err = tx.QueryRow(r.Context(), `
		INSERT INTO guilds (name, invite_code, created_by, server_id, verification_status, verified_at)
		VALUES ($1, $2, $3, $4, 'verified', now())
		RETURNING id`,
		gName, invite, createdBy, sid,
	).Scan(&gid)
	if err != nil {
		return uuid.Nil, err
	}
	if err := tx.Commit(r.Context()); err != nil {
		return uuid.Nil, err
	}
	return gid, nil
}

type guildIdentityError struct{}

func (guildIdentityError) Error() string {
	return "snapshot guild name/realm required"
}

var errGuildIdentity = guildIdentityError{}

func (s *Server) ingestSnapshot(w http.ResponseWriter, r *http.Request, pathGuildID *uuid.UUID) {
	uid := userIDFrom(r.Context())
	var uploader *uuid.UUID
	if uid != uuid.Nil {
		uploader = &uid
	}

	rawBody, err := io.ReadAll(r.Body)
	if err != nil || len(rawBody) == 0 {
		writeError(w, http.StatusBadRequest, "validation_error", "empty body")
		return
	}

	var payload snapshotPayload
	if err := json.Unmarshal(rawBody, &payload); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid snapshot json: "+err.Error())
		return
	}
	if payload.SchemaVersion != 1 || payload.Character.Name == "" || payload.Character.Realm == "" {
		writeError(w, http.StatusBadRequest, "validation_error", "schema_version=1 and character name/realm required")
		return
	}
	captured := payload.CapturedAt.Time
	if captured.IsZero() {
		captured = time.Now().UTC()
		payload.CapturedAt = flexTime{Time: captured}
	}

	var gid uuid.UUID
	if pathGuildID != nil {
		gid = *pathGuildID
	} else {
		resolved, err := s.resolveGuildForUpload(r, &payload, payload.Character.Realm)
		if err != nil {
			if err == errGuildIdentity {
				writeError(w, http.StatusBadRequest, "validation_error", "guild name/realm required in snapshot when guild id omitted")
				return
			}
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		gid = resolved
	}

	// 保留完整原始 payload，仅规范化 captured_at
	var rawMap map[string]json.RawMessage
	if err := json.Unmarshal(rawBody, &rawMap); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid snapshot json")
		return
	}
	normCaptured, _ := json.Marshal(captured.UTC().Format(time.RFC3339))
	rawMap["captured_at"] = normCaptured
	raw, err := json.Marshal(rawMap)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", "marshal failed")
		return
	}

	tx, err := s.pool.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer tx.Rollback(r.Context())

	var (
		charID     uuid.UUID
		lastSnapAt *time.Time
	)
	err = tx.QueryRow(r.Context(), `
		SELECT id, last_snapshot_at FROM characters
		WHERE guild_id = $1 AND realm = $2 AND name = $3`,
		gid, payload.Character.Realm, payload.Character.Name,
	).Scan(&charID, &lastSnapAt)
	if err != nil && err != pgx.ErrNoRows {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	exists := err == nil

	// 已有更新的快照：拒绝用更旧数据覆盖
	if exists && lastSnapAt != nil && lastSnapAt.After(captured) {
		var snapID uuid.UUID
		_ = tx.QueryRow(r.Context(), `
			SELECT id FROM snapshots WHERE character_id = $1
			ORDER BY captured_at DESC NULLS LAST LIMIT 1`, charID,
		).Scan(&snapID)
		_ = tx.Rollback(r.Context())
		writeJSON(w, http.StatusOK, map[string]any{
			"skipped":      true,
			"reason":       "stale_snapshot",
			"character_id": charID,
			"snapshot_id":  snapID,
		})
		return
	}

	if !exists {
		err = tx.QueryRow(r.Context(), `
			INSERT INTO characters (
				guild_id, owner_user_id, name, realm, race, class, spec, level, item_level,
				availability_note, last_snapshot_at, updated_at
			) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,now())
			RETURNING id`,
			gid, uploader,
			payload.Character.Name, payload.Character.Realm,
			payload.Character.Race, payload.Character.Class, payload.Character.Spec,
			payload.Character.Level, payload.Character.ItemLevel,
			payload.Availability, captured,
		).Scan(&charID)
	} else {
		// 最新数据覆盖；登录上传则 owner 改为本次上传者
		_, err = tx.Exec(r.Context(), `
			UPDATE characters SET
				owner_user_id = CASE WHEN $2::uuid IS NOT NULL THEN $2 ELSE owner_user_id END,
				race = $3,
				class = $4,
				spec = $5,
				level = $6,
				item_level = $7,
				availability_note = COALESCE($8, availability_note),
				last_snapshot_at = $9,
				updated_at = now()
			WHERE id = $1`,
			charID, uploader,
			payload.Character.Race, payload.Character.Class, payload.Character.Spec,
			payload.Character.Level, payload.Character.ItemLevel,
			payload.Availability, captured,
		)
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}

	if uploader != nil {
		var uploadEnabled bool
		err = tx.QueryRow(r.Context(), `
			SELECT upload_enabled FROM character_settings
			WHERE user_id = $1 AND character_id = $2`,
			*uploader, charID,
		).Scan(&uploadEnabled)
		if err == nil && !uploadEnabled {
			writeError(w, http.StatusForbidden, "upload_disabled", "character upload disabled by privacy settings")
			return
		}
	}

	if _, err := tx.Exec(r.Context(), `DELETE FROM snapshots WHERE character_id = $1`, charID); err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	var snapID uuid.UUID
	err = tx.QueryRow(r.Context(), `
		INSERT INTO snapshots (character_id, guild_id, uploaded_by, schema_version, addon_version, captured_at, payload)
		VALUES ($1,$2,$3,$4,$5,$6,$7)
		RETURNING id`,
		charID, gid, uploader, payload.SchemaVersion, payload.AddonVersion, captured, raw,
	).Scan(&snapID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"snapshot_id":  snapID,
		"character_id": charID,
		"guild_id":     gid,
	})
}

func (s *Server) handleListCharacters(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	uid := userIDFrom(r.Context())
	role, ok := s.memberRole(r, gid, uid)
	if !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}

	q := `
		SELECT c.id, c.name, c.realm, c.race, c.class, c.spec, c.level, c.item_level, c.last_snapshot_at,
		       EXISTS(SELECT 1 FROM character_favorites f WHERE f.user_id = $2 AND f.character_id = c.id) AS is_favorite,
		       (c.owner_user_id IS NOT NULL AND c.owner_user_id = $2) AS is_mine,
		       snap.payload
		FROM characters c
		LEFT JOIN LATERAL (
			SELECT s.payload
			FROM snapshots s
			WHERE s.character_id = c.id
			ORDER BY s.captured_at DESC NULLS LAST
			LIMIT 1
		) snap ON true
		WHERE c.guild_id = $1`
	args := []any{gid, uid}
	n := 3
	if class := r.URL.Query().Get("class"); class != "" {
		q += ` AND c.class = $` + itoa(n)
		args = append(args, class)
		n++
	}
	if spec := r.URL.Query().Get("spec"); spec != "" {
		q += ` AND c.spec = $` + itoa(n)
		args = append(args, spec)
		n++
	}
	if minIlvl := r.URL.Query().Get("min_ilvl"); minIlvl != "" {
		if v, err := strconv.ParseFloat(minIlvl, 64); err == nil {
			q += ` AND c.item_level >= $` + itoa(n)
			args = append(args, v)
			n++
		}
	}
	if prof := r.URL.Query().Get("profession"); prof != "" {
		q += ` AND EXISTS (
			SELECT 1 FROM snapshots s
			WHERE s.character_id = c.id
			  AND s.payload @> jsonb_build_object('professions', jsonb_build_array(jsonb_build_object('name', $` + itoa(n) + `::text)))
		)`
		args = append(args, prof)
		n++
	}
	if r.URL.Query().Get("has_lockout") == "1" || r.URL.Query().Get("has_lockout") == "true" {
		q += ` AND EXISTS (
			SELECT 1 FROM snapshots s
			WHERE s.character_id = c.id
			  AND jsonb_typeof(s.payload->'lockouts') = 'array'
			  AND jsonb_array_length(s.payload->'lockouts') > 0
			  AND s.captured_at = c.last_snapshot_at
		)`
	}
	q += ` ORDER BY is_favorite DESC, c.name`

	rows, err := s.pool.Query(r.Context(), q, args...)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer rows.Close()

	list := []map[string]any{}
	for rows.Next() {
		var (
			id, name, realm   string
			race, class, spec *string
			level             *int
			ilvl              *float64
			lastSnap          *time.Time
			fav, mine         bool
			payload           []byte
		)
		if err := rows.Scan(&id, &name, &realm, &race, &class, &spec, &level, &ilvl, &lastSnap, &fav, &mine, &payload); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		cid, _ := uuid.Parse(id)
		if !s.canViewCharacter(r, gid, cid, uid, role) {
			continue
		}
		talentSpec, talentPoints, talentLabel := summarizeTalentFromPayload(payload)
		effectiveSpec := talentSpec
		if effectiveSpec == "" && spec != nil {
			effectiveSpec = *spec
		}
		item := map[string]any{
			"id": id, "name": name, "realm": realm,
			"race": race, "class": class, "spec": effectiveSpec,
			"level": level, "item_level": ilvl, "last_snapshot_at": lastSnap,
			"is_favorite": fav, "is_mine": mine,
		}
		if talentPoints != "" {
			item["talent_points"] = talentPoints
		}
		if talentLabel != "" {
			item["talent_label"] = talentLabel
		} else if effectiveSpec != "" {
			item["talent_label"] = effectiveSpec
		}
		if profs := professionsFromPayload(payload); len(profs) > 0 {
			item["professions"] = profs
		}
		if mine {
			var vis string
			errVis := s.pool.QueryRow(r.Context(), `
				SELECT visibility::text FROM character_settings
				WHERE user_id = $1 AND character_id = $2`, uid, cid,
			).Scan(&vis)
			if errVis != nil || vis == "" {
				vis = "guild"
			}
			item["visibility"] = vis
		}
		list = append(list, item)
	}
	writeJSON(w, http.StatusOK, map[string]any{"characters": list})
}

func (s *Server) handlePatchCharacter(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	cid, err := uuid.Parse(r.PathValue("charId"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad character id")
		return
	}
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var req struct {
		AvailabilityNote *string `json:"availability_note"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	if req.AvailabilityNote == nil {
		writeError(w, http.StatusBadRequest, "validation_error", "availability_note required")
		return
	}
	tag, err := s.pool.Exec(r.Context(), `
		UPDATE characters SET
			availability_note = NULLIF($1, ''),
			updated_at = now()
		WHERE id = $2 AND guild_id = $3`,
		*req.AvailabilityNote, cid, gid,
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	if tag.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleGetCharacter(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	cid, err := uuid.Parse(r.PathValue("charId"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad character id")
		return
	}
	uid := userIDFrom(r.Context())
	role, ok := s.memberRole(r, gid, uid)
	if !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	if !s.canViewCharacter(r, gid, cid, uid, role) {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}

	var (
		id, name, realm          string
		race, class, spec, avail *string
		level                    *int
		ilvl                     *float64
		lastSnap                 *time.Time
	)
	err = s.pool.QueryRow(r.Context(), `
		SELECT id, name, realm, race, class, spec, level, item_level, availability_note, last_snapshot_at
		FROM characters WHERE id = $1 AND guild_id = $2`, cid, gid,
	).Scan(&id, &name, &realm, &race, &class, &spec, &level, &ilvl, &avail, &lastSnap)
	if err != nil {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}
	var fav bool
	_ = s.pool.QueryRow(r.Context(), `
		SELECT EXISTS(SELECT 1 FROM character_favorites WHERE user_id = $1 AND character_id = $2)`,
		uid, cid,
	).Scan(&fav)

	var (
		snapID      *string
		payload     []byte
		capturedAt  *time.Time
		addonVer    *string
	)
	_ = s.pool.QueryRow(r.Context(), `
		SELECT id::text, payload, captured_at, addon_version
		FROM snapshots WHERE character_id = $1
		ORDER BY captured_at DESC LIMIT 1`, cid,
	).Scan(&snapID, &payload, &capturedAt, &addonVer)

	out := map[string]any{
		"id": id, "name": name, "realm": realm,
		"race": race, "class": class, "spec": spec,
		"level": level, "item_level": ilvl,
		"availability_note": avail, "last_snapshot_at": lastSnap,
		"is_favorite":       fav,
	}
	if snapID != nil && payload != nil {
		var raw any
		_ = json.Unmarshal(payload, &raw)
		out["latest_snapshot"] = map[string]any{
			"id": *snapID, "captured_at": capturedAt, "addon_version": addonVer, "payload": raw,
		}
	}
	writeJSON(w, http.StatusOK, out)
}

func (s *Server) handleGetSnapshot(w http.ResponseWriter, r *http.Request) {
	sid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad snapshot id")
		return
	}
	var (
		gid                     uuid.UUID
		payload                 []byte
		captured                time.Time
		addon                   *string
		schema                  int
		charID, charName, realm string
	)
	err = s.pool.QueryRow(r.Context(), `
		SELECT s.guild_id, s.payload, s.captured_at, s.addon_version, s.schema_version,
		       c.id::text, c.name, c.realm
		FROM snapshots s
		JOIN characters c ON c.id = s.character_id
		WHERE s.id = $1`, sid,
	).Scan(&gid, &payload, &captured, &addon, &schema, &charID, &charName, &realm)
	if err != nil {
		writeError(w, http.StatusNotFound, "not_found", "snapshot not found")
		return
	}
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var raw any
	_ = json.Unmarshal(payload, &raw)
	writeJSON(w, http.StatusOK, map[string]any{
		"id": sid, "character_id": charID, "character_name": charName, "realm": realm,
		"captured_at": captured, "addon_version": addon, "schema_version": schema,
		"payload": raw,
	})
}

func itoa(n int) string {
	return strconv.Itoa(n)
}
