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

func normalizeScheduleMode(in string) (string, bool) {
	m := strings.ToLower(strings.TrimSpace(in))
	if m == "" {
		return "scheduled", true
	}
	switch m {
	case "fill", "scheduled":
		return m, true
	default:
		return "", false
	}
}

func normalizeCategory(in string) (string, bool) {
	c := strings.ToLower(strings.TrimSpace(in))
	if c == "" {
		return "custom", true
	}
	switch c {
	case "dungeon", "raid", "quest", "battleground", "custom":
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
	"scarlet-monastery-graveyard": {}, "scarlet-monastery-library": {},
	"scarlet-monastery-armory": {}, "scarlet-monastery-cathedral": {},
	"scarlet-monastery": {}, // legacy merged id
	"city-of-dalaran": {}, "gnomeregan": {},
	"razorfen-kraul": {}, "the-sunken-city": {}, "razorfen-downs": {},
	"crodok-hold": {}, "uldaman": {}, "zul-farrak": {}, "maraudon": {},
	"alcaz-island-prison": {}, "sunken-temple": {}, "blackrock-depths": {},
	"dire-maul": {}, "blackthroat-keep": {}, "lower-blackrock-spire": {},
	"upper-blackrock-spire": {}, "scholomance": {}, "stratholme": {},
	"the-shapers-terrace": {},
	// 60 级团本 id 也保留在此，兼容历史 dungeon 类别活动
	"barrow-deeps": {}, "hyjal-summit": {}, "onyxias-lair": {},
}

// Forever raid ids (aligned with @wga/ui FOREVER_RAIDS)
var foreverRaidIDs = map[string]struct{}{
	"barrow-deeps": {}, "hyjal-summit": {}, "onyxias-lair": {},
}

// Forever quest map ids (aligned with @wga/ui FOREVER_ZONES)
var foreverZoneIDs = map[string]struct{}{
	"zephyr-isle": {}, "durotar": {}, "mulgore": {}, "tirisfal-glades": {},
	"elwynn-forest": {}, "dun-morogh": {}, "teldrassil": {},
	"loch-modan": {}, "westfall": {}, "darkshore": {}, "the-barrens": {},
	"redridge-mountains": {}, "stonetalon-mountains": {}, "ashenvale": {},
	"wetlands": {}, "duskwood": {}, "hillsbrad-foothills": {},
	"thousand-needles": {}, "arathi-highlands": {}, "desolace": {},
	"stranglethorn-vale": {}, "alterac-mountains": {}, "dustwallow-marsh": {},
	"badlands": {}, "swamp-of-sorrows": {}, "riverglades": {},
	"feralas": {}, "tanaris": {}, "the-hinterlands": {}, "deadwind-pass": {},
	"searing-gorge": {}, "azshara": {}, "blasted-lands": {}, "felwood": {},
	"ungoro-crater": {}, "burning-steppes": {}, "western-plaguelands": {},
	"eastern-plaguelands": {}, "winterspring": {}, "silithus": {}, "mount-hyjal": {},
}

// Forever battleground ids (aligned with @wga/ui FOREVER_BATTLEGROUNDS)
var foreverBattlegroundIDs = map[string]struct{}{
	"warsong-gulch": {}, "arathi-basin": {},
	"darkspear-islands": {}, "alterac-valley": {},
}

func normalizeInstances(category string, raw []string) ([]string, error) {
	var allow map[string]struct{}
	require := false
	switch category {
	case "dungeon":
		allow = foreverDungeonIDs
		require = true
	case "raid":
		allow = foreverRaidIDs
		require = true
	case "quest":
		allow = foreverZoneIDs
		require = false // 未选 = 不限地图
	case "battleground":
		allow = foreverBattlegroundIDs
		require = false // 未选 = 不限战场
	default:
		return []string{}, nil
	}
	seen := map[string]struct{}{}
	out := make([]string, 0, len(raw))
	for _, id := range raw {
		id = strings.TrimSpace(id)
		if id == "" {
			continue
		}
		if _, ok := allow[id]; !ok {
			return nil, errInvalidInstance(id)
		}
		if _, dup := seen[id]; dup {
			continue
		}
		seen[id] = struct{}{}
		out = append(out, id)
	}
	if require && len(out) == 0 {
		return nil, errNeedInstance
	}
	return out, nil
}

type simpleError string

func (e simpleError) Error() string { return string(e) }

const errNeedInstance simpleError = "dungeon/raid category requires at least one instance"
const errInvalidInstancePrefix = "unknown activity instance: "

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
		SELECT a.id, a.title, a.description, a.starts_at, a.ends_at, a.status::text, a.created_at,
		       a.slots, a.category::text, a.instances, a.schedule_mode::text,
		       a.host_character_id, c.name, c.class, c.spec, c.level, c.item_level
		FROM activities a
		LEFT JOIN characters c ON c.id = a.host_character_id
		WHERE a.guild_id = $1
		  AND a.status <> 'cancelled'
		ORDER BY a.starts_at DESC`, gid)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer rows.Close()
	list := []map[string]any{}
	ids := make([]uuid.UUID, 0, 32)
	for rows.Next() {
		var (
			id                                        uuid.UUID
			title, status, category, scheduleMode     string
			desc                                      *string
			starts                                    time.Time
			ends                                      *time.Time
			created                                   time.Time
			slotsRaw, instRaw                         []byte
			hostID, hostName                          *string
			hostClass, hostSpec                       *string
			hostLevel                                 *int
			hostIlvl                                  *float64
		)
		if err := rows.Scan(&id, &title, &desc, &starts, &ends, &status, &created, &slotsRaw, &category, &instRaw,
			&scheduleMode, &hostID, &hostName, &hostClass, &hostSpec, &hostLevel, &hostIlvl); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		slots := parseSlotsJSON(slotsRaw)
		item := map[string]any{
			"id": id, "title": title, "description": desc,
			"starts_at": starts, "ends_at": ends, "status": status, "created_at": created,
			"slots": slots, "category": category, "instances": parseInstancesJSON(instRaw),
			"schedule_mode": scheduleMode, "host_character_id": hostID,
			"signups": []map[string]any{},
		}
		if hostID != nil {
			item["host_character"] = map[string]any{
				"id": *hostID, "name": hostName, "class": hostClass, "spec": hostSpec,
				"level": hostLevel, "item_level": hostIlvl,
			}
		}
		list = append(list, item)
		ids = append(ids, id)
	}
	if len(ids) > 0 {
		srows, err := s.pool.Query(r.Context(), `
			SELECT s.activity_id, s.id, s.user_id, s.character_id, s.status::text, s.role,
			       s.checked_in_at, c.name, c.class, c.spec, c.level, c.item_level
			FROM activity_signups s
			LEFT JOIN characters c ON c.id = s.character_id
			WHERE s.activity_id = ANY($1)
			  AND s.status IN ('signed', 'checked_in')
			ORDER BY s.signed_at`, ids)
		if err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		defer srows.Close()
		byAct := map[string][]map[string]any{}
		for srows.Next() {
			var (
				aid, sid, uid                 string
				cid, srole                    *string
				st                            string
				checked                       *time.Time
				charName, charClass, charSpec *string
				charLevel                     *int
				charIlvl                      *float64
			)
			if err := srows.Scan(&aid, &sid, &uid, &cid, &st, &srole, &checked,
				&charName, &charClass, &charSpec, &charLevel, &charIlvl); err != nil {
				writeError(w, http.StatusInternalServerError, "server_error", err.Error())
				return
			}
			byAct[aid] = append(byAct[aid], map[string]any{
				"id": sid, "user_id": uid, "character_id": cid,
				"status": st, "role": srole, "checked_in_at": checked,
				"character_name": charName, "character_class": charClass, "character_spec": charSpec,
				"character_level": charLevel, "character_item_level": charIlvl,
			})
		}
		for _, item := range list {
			id, _ := item["id"].(uuid.UUID)
			if arr, ok := byAct[id.String()]; ok {
				item["signups"] = arr
			}
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"activities": list})
}

func (s *Server) handleCreateActivity(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	if _, ok := s.memberRole(r, gid, userIDFrom(r.Context())); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var req struct {
		ID              *uuid.UUID     `json:"id"` // 插件生成的活动 ID；有则幂等创建/更新
		Title           string         `json:"title"`
		Description     string         `json:"description"`
		StartsAt        *time.Time     `json:"starts_at"`
		EndsAt          *time.Time     `json:"ends_at"`
		Slots           *activitySlots `json:"slots"`
		Category        string         `json:"category"`
		Instances       []string       `json:"instances"`
		ScheduleMode    string         `json:"schedule_mode"`
		HostCharacterID *uuid.UUID     `json:"host_character_id"`
		HostRole        string         `json:"host_role"`
	}
	if err := decodeJSON(r, &req); err != nil || strings.TrimSpace(req.Title) == "" {
		writeError(w, http.StatusBadRequest, "validation_error", "title required")
		return
	}
	scheduleMode, okMode := normalizeScheduleMode(req.ScheduleMode)
	if !okMode {
		writeError(w, http.StatusBadRequest, "validation_error", "schedule_mode must be fill|scheduled")
		return
	}
	var startsAt time.Time
	if scheduleMode == "fill" {
		if req.StartsAt != nil && !req.StartsAt.IsZero() {
			startsAt = *req.StartsAt
		} else {
			startsAt = time.Now().UTC()
		}
	} else {
		if req.StartsAt == nil || req.StartsAt.IsZero() {
			writeError(w, http.StatusBadRequest, "validation_error", "starts_at required for scheduled activities")
			return
		}
		startsAt = *req.StartsAt
	}
	if req.HostCharacterID == nil {
		writeError(w, http.StatusBadRequest, "validation_error", "host_character_id required")
		return
	}
	uid := userIDFrom(r.Context())
	var hostOwner *uuid.UUID
	var hostGuild uuid.UUID
	err = s.pool.QueryRow(r.Context(), `
		SELECT guild_id, owner_user_id FROM characters WHERE id = $1`, *req.HostCharacterID,
	).Scan(&hostGuild, &hostOwner)
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "host character not found")
		return
	}
	if hostGuild != gid {
		writeError(w, http.StatusBadRequest, "validation_error", "host character not in this guild")
		return
	}
	if hostOwner == nil || *hostOwner != uid {
		writeError(w, http.StatusBadRequest, "validation_error", "host character must be owned by you")
		return
	}
	category, ok := normalizeCategory(req.Category)
	if !ok {
		writeError(w, http.StatusBadRequest, "validation_error", "category must be dungeon|raid|quest|battleground|custom")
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

	// 插件已带 ID：存在则更新（幂等），不存在则按该 ID 插入
	var id uuid.UUID
	created := true
	if req.ID != nil {
		id = *req.ID
		var existingGuild uuid.UUID
		var existingBy uuid.UUID
		errExist := s.pool.QueryRow(r.Context(), `
			SELECT guild_id, created_by FROM activities WHERE id = $1`, id,
		).Scan(&existingGuild, &existingBy)
		if errExist == nil {
			created = false
			if existingGuild != gid {
				writeError(w, http.StatusConflict, "conflict", "activity id belongs to another guild")
				return
			}
			if !s.canEditActivity(r, gid, id, uid) {
				writeError(w, http.StatusForbidden, "forbidden", "host or officer required")
				return
			}
			_, err = s.pool.Exec(r.Context(), `
				UPDATE activities SET
					title = $1,
					description = NULLIF($2,''),
					starts_at = $3,
					ends_at = $4,
					slots = $5,
					category = $6::activity_category,
					instances = $7,
					schedule_mode = $8::activity_schedule_mode,
					host_character_id = $9,
					updated_at = now()
				WHERE id = $10`,
				strings.TrimSpace(req.Title), req.Description, startsAt, req.EndsAt,
				slotsJSON, category, instJSON, scheduleMode, *req.HostCharacterID, id,
			)
			if err != nil {
				writeError(w, http.StatusInternalServerError, "server_error", err.Error())
				return
			}
		} else {
			err = s.pool.QueryRow(r.Context(), `
				INSERT INTO activities (id, guild_id, title, description, starts_at, ends_at, created_by, slots, category, instances, schedule_mode, host_character_id)
				VALUES ($1,$2,$3,NULLIF($4,''),$5,$6,$7,$8,$9::activity_category,$10,$11::activity_schedule_mode,$12) RETURNING id`,
				id, gid, strings.TrimSpace(req.Title), req.Description, startsAt, req.EndsAt, uid,
				slotsJSON, category, instJSON, scheduleMode, *req.HostCharacterID,
			).Scan(&id)
			if err != nil {
				writeError(w, http.StatusInternalServerError, "server_error", err.Error())
				return
			}
		}
	} else {
		err = s.pool.QueryRow(r.Context(), `
			INSERT INTO activities (guild_id, title, description, starts_at, ends_at, created_by, slots, category, instances, schedule_mode, host_character_id)
			VALUES ($1,$2,NULLIF($3,''),$4,$5,$6,$7,$8::activity_category,$9,$10::activity_schedule_mode,$11) RETURNING id`,
			gid, strings.TrimSpace(req.Title), req.Description, startsAt, req.EndsAt, uid, slotsJSON, category, instJSON, scheduleMode, *req.HostCharacterID,
		).Scan(&id)
		if err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
	}
	// 开组角色自动占一个报名位（默认输出；创建时可带 host_role）
	hostRole := strings.ToLower(strings.TrimSpace(req.HostRole))
	if hostRole != "tank" && hostRole != "healer" && hostRole != "dps" {
		hostRole = "dps"
	}
	_, _ = s.pool.Exec(r.Context(), `
		INSERT INTO activity_signups (activity_id, user_id, character_id, status, role)
		VALUES ($1,$2,$3,'signed'::signup_status,$4)
		ON CONFLICT (activity_id, user_id) DO NOTHING`,
		id, uid, *req.HostCharacterID, hostRole,
	)
	statusCode := http.StatusCreated
	if !created {
		statusCode = http.StatusOK
	}
	writeJSON(w, statusCode, map[string]any{
		"id": id, "slots": slots, "category": category, "instances": instances,
		"schedule_mode": scheduleMode, "starts_at": startsAt,
		"host_character_id": req.HostCharacterID,
		"host_role":         hostRole,
		"upserted":          !created,
	})
}

func (s *Server) canEditActivity(r *http.Request, gid, aid, uid uuid.UUID) bool {
	role, ok := s.memberRole(r, gid, uid)
	if !ok {
		return false
	}
	if roleAtLeast(role, "officer") {
		return true
	}
	var createdBy uuid.UUID
	var hostOwner *uuid.UUID
	err := s.pool.QueryRow(r.Context(), `
		SELECT a.created_by, c.owner_user_id
		FROM activities a
		LEFT JOIN characters c ON c.id = a.host_character_id
		WHERE a.id = $1`, aid,
	).Scan(&createdBy, &hostOwner)
	if err != nil {
		return false
	}
	if createdBy == uid {
		return true
	}
	return hostOwner != nil && *hostOwner == uid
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
	uid := userIDFrom(r.Context())
	if !s.canEditActivity(r, gid, aid, uid) {
		writeError(w, http.StatusForbidden, "forbidden", "host or officer required")
		return
	}
	var req struct {
		Title        *string        `json:"title"`
		Description  *string        `json:"description"`
		StartsAt     *time.Time     `json:"starts_at"`
		EndsAt       *time.Time     `json:"ends_at"`
		Status       *string        `json:"status"`
		Category     *string        `json:"category"`
		ScheduleMode *string        `json:"schedule_mode"`
		Slots        *activitySlots `json:"slots"`
		Instances    *[]string      `json:"instances"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	var categoryArg any
	var categoryStr string
	if req.Category != nil {
		c, ok := normalizeCategory(*req.Category)
		if !ok {
			writeError(w, http.StatusBadRequest, "validation_error", "category must be dungeon|raid|quest|battleground|custom")
			return
		}
		categoryArg = c
		categoryStr = c
	} else {
		_ = s.pool.QueryRow(r.Context(), `SELECT category::text FROM activities WHERE id = $1`, aid).Scan(&categoryStr)
	}
	var scheduleArg any
	if req.ScheduleMode != nil {
		m := strings.TrimSpace(*req.ScheduleMode)
		if m != "fill" && m != "scheduled" {
			writeError(w, http.StatusBadRequest, "validation_error", "schedule_mode must be fill|scheduled")
			return
		}
		scheduleArg = m
	}
	var slotsJSON any
	if req.Slots != nil {
		slots := normalizeSlots(req.Slots)
		b, _ := json.Marshal(slots)
		slotsJSON = b
	}
	var instJSON any
	if req.Instances != nil {
		instances, errInst := normalizeInstances(categoryStr, *req.Instances)
		if errInst != nil {
			writeError(w, http.StatusBadRequest, "validation_error", errInst.Error())
			return
		}
		b, _ := json.Marshal(instances)
		instJSON = b
	}
	_, err = s.pool.Exec(r.Context(), `
		UPDATE activities SET
			title = COALESCE($1, title),
			description = COALESCE($2, description),
			starts_at = COALESCE($3, starts_at),
			ends_at = COALESCE($4, ends_at),
			status = COALESCE($5::activity_status, status),
			category = COALESCE($6::activity_category, category),
			schedule_mode = COALESCE($7::activity_schedule_mode, schedule_mode),
			slots = COALESCE($8, slots),
			instances = COALESCE($9, instances),
			updated_at = now()
		WHERE id = $10`,
		req.Title, req.Description, req.StartsAt, req.EndsAt, req.Status, categoryArg,
		scheduleArg, slotsJSON, instJSON, aid,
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
		gid                                      uuid.UUID
		title, status, category, scheduleMode    string
		desc                                     *string
		starts                                   time.Time
		ends                                     *time.Time
		slotsRaw, instRaw                        []byte
		hostID                                   *string
		hostName, hostClass, hostSpec            *string
		hostLevel                                *int
		hostIlvl                                 *float64
	)
	err = s.pool.QueryRow(r.Context(), `
		SELECT a.guild_id, a.title, a.description, a.starts_at, a.ends_at, a.status::text, a.slots,
		       a.category::text, a.instances, a.schedule_mode::text,
		       a.host_character_id, c.name, c.class, c.spec, c.level, c.item_level
		FROM activities a
		LEFT JOIN characters c ON c.id = a.host_character_id
		WHERE a.id = $1`, aid,
	).Scan(&gid, &title, &desc, &starts, &ends, &status, &slotsRaw, &category, &instRaw,
		&scheduleMode, &hostID, &hostName, &hostClass, &hostSpec, &hostLevel, &hostIlvl)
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
		       s.role, u.username, u.display_name,
		       c.name, c.class, c.spec, c.level, c.item_level
		FROM activity_signups s
		JOIN users u ON u.id = s.user_id
		LEFT JOIN characters c ON c.id = s.character_id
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
			id, uid, st, uname                  string
			cid, note, dname                    *string
			srole                               *string
			charName, charClass, charSpec       *string
			charLevel                           *int
			charIlvl                            *float64
			signed                              time.Time
			checked                             *time.Time
		)
		if err := srows.Scan(&id, &uid, &cid, &st, &note, &signed, &checked, &srole, &uname, &dname,
			&charName, &charClass, &charSpec, &charLevel, &charIlvl); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		row := map[string]any{
			"id": id, "user_id": uid, "character_id": cid, "status": st,
			"note": note, "signed_at": signed, "checked_in_at": checked,
			"role": srole, "username": uname, "display_name": dname,
			"character_name": charName, "character_class": charClass, "character_spec": charSpec,
			"character_level": charLevel, "character_item_level": charIlvl,
		}
		signups = append(signups, row)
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

	out := map[string]any{
		"id": aid, "guild_id": gid, "title": title, "description": desc,
		"starts_at": starts, "ends_at": ends, "status": status, "slots": slots,
		"category": category, "instances": instances, "schedule_mode": scheduleMode,
		"host_character_id": hostID,
		"signups": signups, "roster": roster,
	}
	if hostID != nil {
		out["host_character"] = map[string]any{
			"id": *hostID, "name": hostName, "class": hostClass, "spec": hostSpec,
			"level": hostLevel, "item_level": hostIlvl,
		}
	}
	writeJSON(w, http.StatusOK, out)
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
