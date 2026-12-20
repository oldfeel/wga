package httpapi

import (
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
	"unicode/utf8"
)

type feedbackReq struct {
	Kind         string `json:"kind"`
	AddonVersion string `json:"addon_version"`
	Body         string `json:"body"`
	Contact      string `json:"contact"`
	CaptchaID    string `json:"captcha_id"`
	CaptchaCode  string `json:"captcha_code"`
}

type feedbackLimiter struct {
	mu   sync.Mutex
	hits map[string][]time.Time
}

func newFeedbackLimiter() *feedbackLimiter {
	return &feedbackLimiter{hits: map[string][]time.Time{}}
}

func (l *feedbackLimiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	cut := now.Add(-10 * time.Minute)
	kept := l.hits[key][:0]
	for _, t := range l.hits[key] {
		if t.After(cut) {
			kept = append(kept, t)
		}
	}
	if len(kept) >= 5 {
		l.hits[key] = kept
		return false
	}
	l.hits[key] = append(kept, now)
	return true
}

func clientIP(r *http.Request) string {
	if xff := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); xff != "" {
		return strings.TrimSpace(strings.Split(xff, ",")[0])
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func (s *Server) handleCreateFeedback(w http.ResponseWriter, r *http.Request) {
	var req feedbackReq
	if err := decodeJSON(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "validation_error", "invalid json")
		return
	}
	req.Kind = strings.TrimSpace(req.Kind)
	req.AddonVersion = strings.TrimSpace(req.AddonVersion)
	req.Body = strings.TrimSpace(req.Body)
	req.Contact = strings.TrimSpace(req.Contact)
	req.CaptchaID = strings.TrimSpace(req.CaptchaID)
	req.CaptchaCode = strings.TrimSpace(req.CaptchaCode)
	if req.Kind != "bug" && req.Kind != "suggestion" {
		writeError(w, http.StatusBadRequest, "validation_error", "类型只能是问题或建议")
		return
	}
	if utf8.RuneCountInString(req.Body) < 8 || utf8.RuneCountInString(req.Body) > 2000 {
		writeError(w, http.StatusBadRequest, "validation_error", "说明需要 8 到 2000 字")
		return
	}
	if utf8.RuneCountInString(req.AddonVersion) > 32 || utf8.RuneCountInString(req.Contact) > 120 {
		writeError(w, http.StatusBadRequest, "validation_error", "版本或联系方式过长")
		return
	}
	if req.CaptchaID == "" || req.CaptchaCode == "" || !s.captcha.verify(req.CaptchaID, req.CaptchaCode) {
		writeError(w, http.StatusBadRequest, "validation_error", "验证码不正确")
		return
	}
	if s.feedbackLimit == nil {
		s.feedbackLimit = newFeedbackLimiter()
	}
	if !s.feedbackLimit.allow(clientIP(r)) {
		writeError(w, http.StatusTooManyRequests, "rate_limited", "提交太频繁，请稍后再试")
		return
	}
	var id string
	err := s.pool.QueryRow(r.Context(),
		`INSERT INTO feedback (kind, addon_version, body, contact) VALUES ($1, $2, $3, $4) RETURNING id`,
		req.Kind, req.AddonVersion, req.Body, req.Contact,
	).Scan(&id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", "保存失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "id": id})
}

func (s *Server) handleAdminListFeedback(w http.ResponseWriter, r *http.Request) {
	rows, err := s.pool.Query(r.Context(), `
		SELECT id, kind, addon_version, body, contact, created_at
		FROM feedback
		ORDER BY created_at DESC
		LIMIT 200`)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "server_error", err.Error())
		return
	}
	defer rows.Close()
	type item struct {
		ID           string    `json:"id"`
		Kind         string    `json:"kind"`
		AddonVersion string    `json:"addon_version"`
		Body         string    `json:"body"`
		Contact      string    `json:"contact"`
		CreatedAt    time.Time `json:"created_at"`
	}
	list := []item{}
	for rows.Next() {
		var it item
		if err := rows.Scan(&it.ID, &it.Kind, &it.AddonVersion, &it.Body, &it.Contact, &it.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, "server_error", err.Error())
			return
		}
		list = append(list, it)
	}
	writeJSON(w, http.StatusOK, map[string]any{"feedback": list})
}
