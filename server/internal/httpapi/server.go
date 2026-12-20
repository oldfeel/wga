package httpapi

import (
	"net/http"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/shupi-studio/wga/server/internal/auth"
	"github.com/shupi-studio/wga/server/internal/config"
)

type Server struct {
	cfg           config.Config
	pool          *pgxpool.Pool
	tokens        *auth.TokenService
	captcha       *captchaStore
	feedbackLimit *feedbackLimiter
}

func New(cfg config.Config, pool *pgxpool.Pool, tokens *auth.TokenService) *Server {
	return &Server{cfg: cfg, pool: pool, tokens: tokens, captcha: newCaptchaStore(), feedbackLimit: newFeedbackLimiter()}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", s.handleHealth)

	mux.HandleFunc("GET /api/v1/auth/captcha", s.handleCaptcha)
	mux.HandleFunc("POST /api/v1/feedback", s.handleCreateFeedback)
	mux.HandleFunc("GET /api/v1/admin/feedback", s.requireAdmin(s.handleAdminListFeedback))
	mux.HandleFunc("POST /api/v1/auth/register", s.handleRegister)
	mux.HandleFunc("POST /api/v1/auth/login", s.handleLogin)
	mux.HandleFunc("GET /api/v1/auth/me", s.requireAuth(s.handleMe))

	mux.HandleFunc("GET /api/v1/guilds/lookup", s.requireAuth(s.handleLookupGuild))
	mux.HandleFunc("POST /api/v1/guilds", s.requireAuth(s.handleCreateGuild))
	mux.HandleFunc("POST /api/v1/guilds/ensure", s.requireAuth(s.handleEnsureGuild))
	mux.HandleFunc("POST /api/v1/guilds/join", s.requireAuth(s.handleJoinGuild))
	mux.HandleFunc("GET /api/v1/guilds/{id}", s.requireAuth(s.handleGetGuild))
	mux.HandleFunc("POST /api/v1/guilds/{id}/verification-applications", s.requireAuth(s.handleRequestGuildVerification))
	mux.HandleFunc("POST /api/v1/guilds/{id}/invite/rotate", s.requireAuth(s.handleRotateInvite))
	mux.HandleFunc("GET /api/v1/guilds/{id}/members", s.requireAuth(s.handleListMembers))
	mux.HandleFunc("PATCH /api/v1/guilds/{id}/members/{userId}", s.requireAuth(s.handlePatchMember))
	mux.HandleFunc("POST /api/v1/guilds/{id}/join-applications", s.requireAuth(s.handleCreateJoinApplication))
	mux.HandleFunc("GET /api/v1/guilds/{id}/join-applications", s.requireAuth(s.handleListJoinApplications))
	mux.HandleFunc("POST /api/v1/guilds/{id}/join-applications/{appId}/decide", s.requireAuth(s.handleDecideJoinApplication))
	mux.HandleFunc("POST /api/v1/guilds/{id}/claim-applications", s.requireAuth(s.handleCreateClaimApplication))

	mux.HandleFunc("GET /api/v1/admin/guilds", s.requireAdmin(s.handleAdminListGuilds))
	mux.HandleFunc("POST /api/v1/admin/guilds/{id}/verify", s.requireAdmin(s.handleAdminVerifyGuild))
	mux.HandleFunc("GET /api/v1/admin/claim-applications", s.requireAdmin(s.handleAdminListClaims))
	mux.HandleFunc("POST /api/v1/admin/claim-applications/{appId}/decide", s.requireAdmin(s.handleAdminDecideClaim))
	mux.HandleFunc("GET /api/v1/guilds/{id}/characters", s.requireAuth(s.handleListCharacters))
	mux.HandleFunc("POST /api/v1/guilds/{id}/characters/ensure", s.requireAuth(s.handleEnsureCharacter))
	mux.HandleFunc("GET /api/v1/guilds/{id}/characters/{charId}", s.requireAuth(s.handleGetCharacter))
	mux.HandleFunc("PATCH /api/v1/guilds/{id}/characters/{charId}", s.requireAuth(s.handlePatchCharacter))
	mux.HandleFunc("GET /api/v1/guilds/{id}/characters/{charId}/settings", s.requireAuth(s.handleGetCharacterSettings))
	mux.HandleFunc("PATCH /api/v1/guilds/{id}/characters/{charId}/settings", s.requireAuth(s.handlePatchCharacterSettings))
	mux.HandleFunc("POST /api/v1/guilds/{id}/characters/{charId}/favorite", s.requireAuth(s.handleFavoriteCharacter))
	mux.HandleFunc("DELETE /api/v1/guilds/{id}/characters/{charId}/favorite", s.requireAuth(s.handleUnfavoriteCharacter))
	// 上传快照：可匿名；有 token 则记 uploaded_by / 更新 owner；同角色以更新 captured_at 为准
	mux.HandleFunc("POST /api/v1/snapshots", s.optionalAuth(s.handleUploadSnapshotOpen))
	mux.HandleFunc("POST /api/v1/guilds/{id}/snapshots", s.optionalAuth(s.handleUploadSnapshot))
	mux.HandleFunc("GET /api/v1/snapshots/{id}", s.requireAuth(s.handleGetSnapshot))

	mux.HandleFunc("GET /api/v1/guilds/{id}/activities", s.requireAuth(s.handleListActivities))
	mux.HandleFunc("POST /api/v1/guilds/{id}/activities", s.requireAuth(s.handleCreateActivity))
	mux.HandleFunc("GET /api/v1/activities/{id}", s.requireAuth(s.handleGetActivity))
	mux.HandleFunc("PATCH /api/v1/activities/{id}", s.requireAuth(s.handlePatchActivity))
	mux.HandleFunc("POST /api/v1/activities/{id}/signups", s.requireAuth(s.handleSignup))
	mux.HandleFunc("POST /api/v1/activities/{id}/check-in", s.requireAuth(s.handleCheckIn))
	mux.HandleFunc("PUT /api/v1/activities/{id}/roster", s.requireAuth(s.handlePutRoster))

	mux.HandleFunc("GET /api/v1/guilds/{id}/announcements", s.requireAuth(s.handleListAnnouncements))
	mux.HandleFunc("POST /api/v1/guilds/{id}/announcements", s.requireAuth(s.handleCreateAnnouncement))

	return withCORS(s.cfg.CORSOrigin, mux)
}
