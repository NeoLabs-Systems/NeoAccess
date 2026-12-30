package auth

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strconv"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/passhash"
	"github.com/NeoLabs-Systems/neolabs-go/sessionx"
)

// sessionRecheckInterval bounds how long an open WebSocket outlives a revoked
// session or a disabled account.
const sessionRecheckInterval = 10 * time.Second

// dummyHash is verified when no account matches, so a sign-in for an unknown
// name takes as long as one for a known name.
var dummyHash = sync.OnceValue(func() string {
	h, _ := passhash.Hash("neoaccess-no-such-account", passhash.DefaultCost)
	return h
})

// passwordChangeAllowed lists what an account with a temporary password may
// call: changing it, plus the plain listings the web client loads at sign-in.
var passwordChangeAllowed = map[string]bool{
	"GET /api/auth/me":          true,
	"PUT /api/account/password": true,
	"GET /api/groups":           true,
	"GET /api/hosts":            true,
	"GET /api/snippets":         true,
	"GET /api/extensions":       true,
	"GET /api/ai/status":        true,
}

// ActiveUserID returns the signed-in account id, or 0 when the account is
// gone, disabled, or still has to replace a temporary password. Routes that are
// not wrapped in RequireAuth must use it instead of CurrentUserID.
func (s *Service) ActiveUserID(r *http.Request) int64 {
	uid := CurrentUserID(r)
	if uid == 0 {
		return 0
	}
	u, err := s.getUserByID(r.Context(), uid)
	if err != nil || u.Disabled || u.MustChangePassword {
		return 0
	}
	return uid
}

// RevokeSessions signs an account out everywhere.
func (s *Service) RevokeSessions(ctx context.Context, userID int64) error {
	if s.sessStore == nil {
		return nil
	}
	return s.sessStore.DestroyForUser(ctx, strconv.FormatInt(userID, 10))
}

// WatchSession calls cancel once the session behind r is revoked or its account
// is disabled or deleted. It returns when ctx ends; run it in a goroutine.
func (s *Service) WatchSession(ctx context.Context, r *http.Request, cancel context.CancelFunc) {
	uid := CurrentUserID(r)
	sess := sessionx.FromContext(r.Context())
	if uid == 0 || sess == nil {
		cancel()
		return
	}
	sid := sess.ID()
	t := time.NewTicker(sessionRecheckInterval)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
		if !s.sessionAlive(ctx, uid, sid) {
			cancel()
			return
		}
	}
}

func (s *Service) sessionAlive(ctx context.Context, uid int64, sid string) bool {
	u, err := s.getUserByID(ctx, uid)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && u.Disabled) {
		return false
	}
	if s.sessStore != nil {
		if data, err := s.sessStore.Get(ctx, sid); err == nil && data == nil {
			return false
		}
	}
	return true // a passing database error does not end a live session
}
