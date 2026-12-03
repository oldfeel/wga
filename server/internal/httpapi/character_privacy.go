package httpapi

import (
	"net/http"
	"strings"

	"github.com/google/uuid"
)

func (s *Server) assertGuildCharacter(r *http.Request, guildID, charID uuid.UUID) (ownerID *uuid.UUID, ok bool) {
	var owner *uuid.UUID
	err := s.pool.QueryRow(r.Context(), `
		SELECT owner_user_id FROM characters WHERE id = $1 AND guild_id = $2`,
		charID, guildID,
	).Scan(&owner)
	if err != nil {
		return nil, false
	}
	return owner, true
}

func (s *Server) handleGetCharacterSettings(w http.ResponseWriter, r *http.Request) {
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
	if _, ok := s.memberRole(r, gid, uid); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	owner, ok := s.assertGuildCharacter(r, gid, cid)
	if !ok {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}
	if owner == nil || *owner != uid {
		writeError(w, http.StatusForbidden, "forbidden", "not character owner")
		return
	}
	var (
		vis            string
		hidden, upload bool
	)
	err = s.pool.QueryRow(r.Context(), `
		SELECT visibility::text, hidden, upload_enabled
		FROM character_settings WHERE user_id = $1 AND character_id = $2`,
		uid, cid,
	).Scan(&vis, &hidden, &upload)
	if err != nil {
		writeJSON(w, http.StatusOK, map[string]any{
			"character_id":   cid,
			"visibility":     "guild",
			"hidden":         false,
			"upload_enabled": true,
		})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"character_id": cid, "visibility": vis, "hidden": hidden, "upload_enabled": upload,
	})
}

func (s *Server) handlePatchCharacterSettings(w http.ResponseWriter, r *http.Request) {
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
	if _, ok := s.memberRole(r, gid, uid); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	owner, ok := s.assertGuildCharacter(r, gid, cid)
	if !ok {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}
	if owner == nil || *owner != uid {
		writeError(w, http.StatusForbidden, "forbidden", "not character owner")
		return
	}
	var req struct {
		Visibility    *string `json:"visibility"`
		Hidden        *bool   `json:"hidden"`
		UploadEnabled *bool   `json:"upload_enabled"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	vis := "guild"
	hidden := false
	upload := true
	_ = s.pool.QueryRow(r.Context(), `
		SELECT visibility::text, hidden, upload_enabled
		FROM character_settings WHERE user_id = $1 AND character_id = $2`,
		uid, cid,
	).Scan(&vis, &hidden, &upload)
	if req.Visibility != nil {
		v := strings.ToLower(strings.TrimSpace(*req.Visibility))
		if v != "guild" && v != "officers" && v != "private" {
			writeError(w, http.StatusBadRequest, "validation_error", "visibility must be guild|officers|private")
			return
		}
		vis = v
	}
	if req.Hidden != nil {
		hidden = *req.Hidden
	}
	if req.UploadEnabled != nil {
		upload = *req.UploadEnabled
	}
	_, err = s.pool.Exec(r.Context(), `
		INSERT INTO character_settings (user_id, character_id, visibility, hidden, upload_enabled, updated_at)
		VALUES ($1, $2, $3::character_visibility, $4, $5, now())
		ON CONFLICT (user_id, character_id) DO UPDATE SET
			visibility = EXCLUDED.visibility,
			hidden = EXCLUDED.hidden,
			upload_enabled = EXCLUDED.upload_enabled,
			updated_at = now()`,
		uid, cid, vis, hidden, upload,
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"character_id": cid, "visibility": vis, "hidden": hidden, "upload_enabled": upload,
	})
}

func (s *Server) handleFavoriteCharacter(w http.ResponseWriter, r *http.Request) {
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
	if _, ok := s.memberRole(r, gid, uid); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	if _, ok := s.assertGuildCharacter(r, gid, cid); !ok {
		writeError(w, http.StatusNotFound, "not_found", "character not found")
		return
	}
	_, err = s.pool.Exec(r.Context(), `
		INSERT INTO character_favorites (user_id, character_id)
		VALUES ($1, $2) ON CONFLICT DO NOTHING`,
		uid, cid,
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "favorited": true})
}

func (s *Server) handleUnfavoriteCharacter(w http.ResponseWriter, r *http.Request) {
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
	if _, ok := s.memberRole(r, gid, uid); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	_, _ = s.pool.Exec(r.Context(), `
		DELETE FROM character_favorites WHERE user_id = $1 AND character_id = $2`,
		uid, cid,
	)
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "favorited": false})
}

// handleEnsureCharacter upserts a guild character owned by the caller (for host selection without prior snapshot).
func (s *Server) handleEnsureCharacter(w http.ResponseWriter, r *http.Request) {
	gid, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "bad guild id")
		return
	}
	uid := userIDFrom(r.Context())
	if _, ok := s.memberRole(r, gid, uid); !ok {
		writeError(w, http.StatusForbidden, "forbidden", "not a guild member")
		return
	}
	var req struct {
		Name  string  `json:"name"`
		Realm string  `json:"realm"`
		Class *string `json:"class"`
		Spec  *string `json:"spec"`
		Level *int    `json:"level"`
	}
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	name := strings.TrimSpace(req.Name)
	realm := strings.TrimSpace(req.Realm)
	if name == "" || realm == "" {
		writeError(w, http.StatusBadRequest, "validation_error", "name and realm required")
		return
	}
	var id uuid.UUID
	err = s.pool.QueryRow(r.Context(), `
		INSERT INTO characters (guild_id, owner_user_id, name, realm, class, spec, level, updated_at)
		VALUES ($1,$2,$3,$4,$5,$6,$7,now())
		ON CONFLICT (guild_id, realm, name) DO UPDATE SET
			owner_user_id = COALESCE(characters.owner_user_id, EXCLUDED.owner_user_id),
			class = COALESCE(EXCLUDED.class, characters.class),
			spec = COALESCE(EXCLUDED.spec, characters.spec),
			level = COALESCE(EXCLUDED.level, characters.level),
			updated_at = now()
		RETURNING id`,
		gid, uid, name, realm, req.Class, req.Spec, req.Level,
	).Scan(&id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	// Must end up owned by caller (reject if someone else already claimed)
	var owner *uuid.UUID
	_ = s.pool.QueryRow(r.Context(), `SELECT owner_user_id FROM characters WHERE id = $1`, id).Scan(&owner)
	if owner == nil || *owner != uid {
		writeError(w, http.StatusForbidden, "forbidden", "character already owned by another user")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"id": id, "name": name, "realm": realm, "is_mine": true,
		"class": req.Class, "spec": req.Spec,
	})
}

// canViewCharacter applies guild-scoped privacy. Owner always sees own chars.
func (s *Server) canViewCharacter(r *http.Request, guildID, charID, viewer uuid.UUID, viewerRole string) bool {
	owner, ok := s.assertGuildCharacter(r, guildID, charID)
	if !ok {
		return false
	}
	if owner != nil && *owner == viewer {
		return true
	}
	var (
		vis    string
		hidden bool
	)
	err := s.pool.QueryRow(r.Context(), `
		SELECT COALESCE(cs.visibility::text, 'guild'), COALESCE(cs.hidden, false)
		FROM characters c
		LEFT JOIN character_settings cs ON cs.character_id = c.id AND cs.user_id = c.owner_user_id
		WHERE c.id = $1 AND c.guild_id = $2`,
		charID, guildID,
	).Scan(&vis, &hidden)
	if err != nil {
		return true // no settings → guild default
	}
	if hidden {
		return false
	}
	switch vis {
	case "private":
		return false
	case "officers":
		return roleAtLeast(viewerRole, "officer")
	default:
		return true
	}
}
