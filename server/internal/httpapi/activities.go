package httpapi

import (
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
)

type activitySlots struct {
	Tank   int `json:"tank"`
	Healer int `json:"healer"`
	DPS    int `json:"dps"`
}

func normalizeSlots(in *activitySlots) activitySlots {
	out := activitySlots{Tank: 2, Healer: 4, DPS: 14}
	if in == nil {
		return out
	}
	if in.Tank >= 0 {
		out.Tank = in.Tank
	}
	if in.Healer >= 0 {
		out.Healer = in.Healer
	}
	if in.DPS >= 0 {
		out.DPS = in.DPS
	}
	return out
}

func parseSlotsJSON(raw []byte) activitySlots {
	var s activitySlots
	if len(raw) == 0 || json.Unmarshal(raw, &s) != nil {
		return normalizeSlots(nil)
	}
	return normalizeSlots(&s)
}

func normalizeCategory(in string) (string, bool) {
	c := strings.ToLower(strings.TrimSpace(in))
	if c == "" {
		return "custom", true
	}
	switch c {
	case "dungeon", "quest", "battleground", "custom":
		return c, true
	default:
		return "", false
	}
}

// Forever LFG dungeon ids (aligned with @wga/ui FOREVER_DUNGEONS)
var foreverDungeonIDs = map[string]struct{}{
	"ragefire-chasm": {}, "halls-of-thane": {}, "ruins-of-lordaeron": {},
	"wailing-caverns": {}, "the-deadmines": {}, "shadowfang-keep": {},
	"blackfathom-deeps": {}, "the-stockade": {}, "wetlands-excavation": {},
	"scarlet-monastery": {}, "city-of-dalaran": {}, "gnomeregan": {},
	"razorfen-kraul": {}, "the-sunken-city": {}, "razorfen-downs": {},
	"crodok-hold": {}, "uldaman": {}, "zul-farrak": {}, "maraudon": {},
	"alcaz-island-prison": {}, "sunken-temple": {}, "blackrock-depths": {},
	"dire-maul": {}, "blackthroat-keep": {}, "lower-blackrock-spire": {},
	"upper-blackrock-spire": {}, "scholomance": {}, "stratholme": {},
	"the-shapers-terrace": {},
}

func normalizeInstances(category string, raw []string) ([]string, error) {
	if category != "dungeon" {
		return []string{}, nil
	}
	seen := map[string]struct{}{}
	out := make([]string, 0, len(raw))
	for _, id := range raw {
		id = strings.TrimSpace(id)
		if id == "" {
			continue
		}
		if _, ok := foreverDungeonIDs[id]; !ok {
			return nil, errInvalidInstance(id)
		}
		if _, dup := seen[id]; dup {
			continue
		}
		seen[id] = struct{}{}
		out = append(out, id)
	}
	if len(out) == 0 {
		return nil, errNeedInstance
	}
	return out, nil
}

type simpleError string

func (e simpleError) Error() string { return string(e) }

const errNeedInstance simpleError = "dungeon category requires at least one instance"
const errInvalidInstancePrefix = "unknown dungeon instance: "

func errInvalidInstance(id string) error {
	return simpleError(errInvalidInstancePrefix + id)
}

func parseInstancesJSON(raw []byte) []string {
	if len(raw) == 0 {
		return []string{}
	}
	var ids []string
	if json.Unmarshal(raw, &ids) != nil {
		return []string{}
	}
	return ids
}

func (s *Server) handleListActivities(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	rows, err := s.pool.Query(r.Context(), `
		SELECT id, title, description, starts_at, ends_at, status::text, created_at, slots, category::text, instances
		FROM activities WHERE guild_id = $1 ORDER BY starts_at DESC`, gid)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer rows.Close()
	list := []map[string]any{}
	for rows.Next() {
		var (
			id, title, status, category string
			desc                        *string
			starts                      time.Time
			ends                        *time.Time
			created                     time.Time
			slotsRaw, instRaw           []byte
		)
		if err := rows.Scan(&id, &title, &desc, &starts, &ends, &status, &created, &slotsRaw, &category, &instRaw); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		slots := parseSlotsJSON(slotsRaw)
		list = append(list, map[string]any{
			"id": id, "title": title, "description": desc,
			"starts_at": starts, "ends_at": ends, "status": status, "created_at": created,
			"slots": slots, "category": category, "instances": parseInstancesJSON(instRaw),
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"activities": list})
}

func (s *Server) handleCreateActivity(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	role, ok := s.memberRole(r, gid, userIDFrom(r.Context()))
	if !ok || !roleAtLeast(role, "officer") {
		writeError(w, http.StatusForbidden, "forbidden", "officer or owner required")
		return
	}
	var req struct {
		Title       string         `json:"title"`
		Description string         `json:"description"`
		StartsAt    time.Time      `json:"starts_at"`
		EndsAt      *time.Time     `json:"ends_at"`
		Slots       *activitySlots `json:"slots"`
		Category    string         `json:"category"`
		Instances   []string       `json:"instances"`
	}
	if err := decodeJSON(r, &req); err != nil || strings.TrimSpace(req.Title) == "" || req.StartsAt.IsZero() {
		writeError(w, http.StatusBadRequest, "validation_error", "title and starts_at required")
		return
	}
	category, ok := normalizeCategory(req.Category)
	if !ok {
		writeError(w, http.StatusBadRequest, "validation_error", "category must be dungeon|quest|battleground|custom")
		return
	}
	instances, errInst := normalizeInstances(category, req.Instances)
	if errInst != nil {
		writeError(w, http.StatusBadRequest, "validation_error", errInst.Error())
		return
	}
	slots := normalizeSlots(req.Slots)
	slotsJSON, _ := json.Marshal(slots)
	instJSON, _ := json.Marshal(instances)
	var id uuid.UUID
	err = s.pool.QueryRow(r.Context(), `
		INSERT INTO activities (guild_id, title, description, starts_at, ends_at, created_by, slots, category, instances)
		VALUES ($1,$2,NULLIF($3,''),$4,$5,$6,$7,$8::activity_category,$9) RETURNING id`,
		gid, strings.TrimSpace(req.Title), req.Description, req.StartsAt, req.EndsAt, userIDFrom(r.Context()), slotsJSON, category, instJSON,
	).Scan(&id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"id": id, "slots": slots, "category": category, "instances": instances})
}

func (s *Server) handlePatchActivity(w http.ResponseWriter, r *http.Request) {
	aid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad activity id")
		return
	}
	var gid uuid.UUID
	if err := s.pool.QueryRow(r.Context(), `SELECT guild_id FROM activities WHERE id = $1`, aid).Scan(&gid); err != nil {
		writeError(w, http.StatusNotFound, "not_found", "activity not found")
		return
	}
	role, ok := s.memberRole(r, gid, userIDFrom(r.Context()))
	if !ok || !roleAtLeast(role, "officer") {
		writeError(w, http.StatusForbidden, "forbidden", "officer or owner required")
		return
	}
	var req struct {
		Title       *string    `json:"title"`
		Description *string    `json:"description"`
		StartsAt    *time.Time `json:"starts_at"`
		EndsAt      *time.Time `json:"ends_at"`
		Status      *string    `json:"status"`
		Category    *string    `json:"category"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	var categoryArg any
	if req.Category != nil {
		c, ok := normalizeCategory(*req.Category)
		if !ok {
			writeError(w, http.StatusBadRequest, "validation_error", "category must be dungeon|quest|battleground|custom")
			return
		}
		categoryArg = c
	}
	_, err = s.pool.Exec(r.Context(), `
		UPDATE activities SET
			title = COALESCE($1, title),
			description = COALESCE($2, description),
			starts_at = COALESCE($3, starts_at),
			ends_at = COALESCE($4, ends_at),
			status = COALESCE($5::activity_status, status),
			category = COALESCE($6::activity_category, category),
			updated_at = now()
		WHERE id = $7`,
		req.Title, req.Description, req.StartsAt, req.EndsAt, req.Status, categoryArg, aid,
	)
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handleGetActivity(w http.ResponseWriter, r *http.Request) {
	aid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad activity id")
		return
	}
	var (
		gid                     uuid.UUID
		title, status, category string
		desc                    *string
		starts                  time.Time
		ends                    *time.Time
		slotsRaw, instRaw       []byte
	)
	err = s.pool.QueryRow(r.Context(), `
		SELECT guild_id, title, description, starts_at, ends_at, status::text, slots, category::text, instances
		FROM activities WHERE id = $1`, aid,
	).Scan(&gid, &title, &desc, &starts, &ends, &status, &slotsRaw, &category, &instRaw)
	if err != nil {
		writeError(w, http.StatusNotFound, "not_found", "activity not found")
		return
	}
	instances := parseInstancesJSON(instRaw)
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	slots := parseSlotsJSON(slotsRaw)

	srows, err := s.pool.Query(r.Context(), `
		SELECT s.id, s.user_id, s.character_id, s.status::text, s.note, s.signed_at, s.checked_in_at,
		       s.role, u.username, u.display_name
		FROM activity_signups s
		JOIN users u ON u.id = s.user_id
		WHERE s.activity_id = $1
		ORDER BY s.signed_at`, aid)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer srows.Close()
	signups := []map[string]any{}
	for srows.Next() {
		var (
			id, uid, st, uname string
			cid, note, dname   *string
			srole              *string
			signed             time.Time
			checked            *time.Time
		)
		if err := srows.Scan(&id, &uid, &cid, &st, &note, &signed, &checked, &srole, &uname, &dname); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		signups = append(signups, map[string]any{
			"id": id, "user_id": uid, "character_id": cid, "status": st,
			"note": note, "signed_at": signed, "checked_in_at": checked,
			"role": srole, "username": uname, "display_name": dname,
		})
	}

	rrows, err := s.pool.Query(r.Context(), `
		SELECT id, character_id, user_id, group_name, slot_role, sort_order, note
		FROM activity_rosters WHERE activity_id = $1 ORDER BY sort_order`, aid)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer rrows.Close()
	roster := []map[string]any{}
	for rrows.Next() {
		var (
			id                 string
			cid, uid           *string
			group, slot, note  *string
			sort               int
		)
		if err := rrows.Scan(&id, &cid, &uid, &group, &slot, &sort, &note); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		roster = append(roster, map[string]any{
			"id": id, "character_id": cid, "user_id": uid,
			"group_name": group, "slot_role": slot, "sort_order": sort, "note": note,
		})
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"id": aid, "guild_id": gid, "title": title, "description": desc,
		"starts_at": starts, "ends_at": ends, "status": status, "slots": slots,
		"category": category, "instances": instances,
		"signups": signups, "roster": roster,
	})
}

func (s *Server) handleSignup(w http.ResponseWriter, r *http.Request) {
	aid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad activity id")
		return
	}
	var (
		gid      uuid.UUID
		slotsRaw []byte
	)
	if err := s.pool.QueryRow(r.Context(), `SELECT guild_id, slots FROM activities WHERE id = $1`, aid).Scan(&gid, &slotsRaw); err != nil {
		writeError(w, http.StatusNotFound, "not_found", "activity not found")
		return
	}
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var req struct {
		CharacterID *uuid.UUID `json:"character_id"`
		Status      string     `json:"status"`
		Role        string     `json:"role"`
		Note        string     `json:"note"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	st := strings.ToLower(strings.TrimSpace(req.Status))
	if st == "" {
		st = "signed"
	}
	role := strings.ToLower(strings.TrimSpace(req.Role))
	switch st {
	case "signed", "checked_in":
		if role != "tank" && role != "healer" && role != "dps" {
			writeError(w, http.StatusBadRequest, "validation_error", "role must be tank|healer|dps for signup")
			return
		}
	case "backup", "declined":
		role = ""
	default:
		writeError(w, http.StatusBadRequest, "validation_error", "status must be signed|backup|declined")
		return
	}

	// RaidHelper: role full → auto bench (backup)
	if st == "signed" {
		slots := parseSlotsJSON(slotsRaw)
		cap := 0
		switch role {
		case "tank":
			cap = slots.Tank
		case "healer":
			cap = slots.Healer
		case "dps":
			cap = slots.DPS
		}
		var cnt int
		_ = s.pool.QueryRow(r.Context(), `
			SELECT count(*) FROM activity_signups
			WHERE activity_id = $1 AND role = $2 AND status IN ('signed','checked_in')
			  AND user_id <> $3`,
			aid, role, userIDFrom(r.Context()),
		).Scan(&cnt)
		if cap >= 0 && cnt >= cap {
			st = "backup"
			role = ""
		}
	}

	uid := userIDFrom(r.Context())
	var roleArg any
	if role == "" {
		roleArg = nil
	} else {
		roleArg = role
	}
	var id uuid.UUID
	err = s.pool.QueryRow(r.Context(), `
		INSERT INTO activity_signups (activity_id, user_id, character_id, status, note, role)
		VALUES ($1,$2,$3,$4::signup_status,NULLIF($5,''),$6)
		ON CONFLICT (activity_id, user_id) DO UPDATE SET
			character_id = EXCLUDED.character_id,
			status = EXCLUDED.status,
			note = EXCLUDED.note,
			role = EXCLUDED.role,
			signed_at = now(),
			checked_in_at = CASE
				WHEN EXCLUDED.status = 'checked_in' THEN COALESCE(activity_signups.checked_in_at, now())
				ELSE NULL
			END
		RETURNING id`,
		aid, uid, req.CharacterID, st, req.Note, roleArg,
	).Scan(&id)
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"id": id, "status": st, "role": roleArg})
}

func (s *Server) handleCheckIn(w http.ResponseWriter, r *http.Request) {
	aid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad activity id")
		return
	}
	var gid uuid.UUID
	if err := s.pool.QueryRow(r.Context(), `SELECT guild_id FROM activities WHERE id = $1`, aid).Scan(&gid); err != nil {
		writeError(w, http.StatusNotFound, "not_found", "activity not found")
		return
	}
	role, ok := s.memberRole(r, gid, userIDFrom(r.Context()))
	if !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var req struct {
		UserID *uuid.UUID `json:"user_id"`
	}
	_ = decodeJSON(r, &req)
	target := userIDFrom(r.Context())
	if req.UserID != nil {
		if !roleAtLeast(role, "officer") && *req.UserID != target {
			writeError(w, http.StatusForbidden, "forbidden", "cannot check in others")
			return
		}
		target = *req.UserID
	}
	tag, err := s.pool.Exec(r.Context(), `
		UPDATE activity_signups
		SET status = 'checked_in', checked_in_at = now()
		WHERE activity_id = $1 AND user_id = $2`, aid, target)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	if tag.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "not_found", "signup not found; sign up first")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (s *Server) handlePutRoster(w http.ResponseWriter, r *http.Request) {
	aid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad activity id")
		return
	}
	var gid uuid.UUID
	if err := s.pool.QueryRow(r.Context(), `SELECT guild_id FROM activities WHERE id = $1`, aid).Scan(&gid); err != nil {
		writeError(w, http.StatusNotFound, "not_found", "activity not found")
		return
	}
	role, ok := s.memberRole(r, gid, userIDFrom(r.Context()))
	if !ok || !roleAtLeast(role, "officer") {
		writeError(w, http.StatusForbidden, "forbidden", "officer or owner required")
		return
	}
	var req struct {
		Roster []struct {
			CharacterID *uuid.UUID `json:"character_id"`
			UserID      *uuid.UUID `json:"user_id"`
			GroupName   string     `json:"group_name"`
			SlotRole    string     `json:"slot_role"`
			SortOrder   int        `json:"sort_order"`
			Note        string     `json:"note"`
		} `json:"roster"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	tx, err := s.pool.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer tx.Rollback(r.Context())
	if _, err := tx.Exec(r.Context(), `DELETE FROM activity_rosters WHERE activity_id = $1`, aid); err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	for _, row := range req.Roster {
		_, err := tx.Exec(r.Context(), `
			INSERT INTO activity_rosters (activity_id, character_id, user_id, group_name, slot_role, sort_order, note)
			VALUES ($1,$2,$3,NULLIF($4,''),NULLIF($5,''),$6,NULLIF($7,''))`,
			aid, row.CharacterID, row.UserID, row.GroupName, row.SlotRole, row.SortOrder, row.Note,
		)
		if err != nil {
			writeError(w, http.StatusBadRequest, "validation_error", err.Error())
			return
		}
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "count": len(req.Roster)})
}
