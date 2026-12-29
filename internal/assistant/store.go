package assistant

import (
	"context"
	"database/sql"
	"errors"

	"github.com/NeoLabs-Systems/neolabs-go/agent/host"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
)

type sqlStore struct {
	db *dbx.DB
}

func (s *sqlStore) Load(ctx context.Context, key host.Key) ([]byte, error) {
	var raw string
	err := s.db.R.QueryRowContext(
		ctx,
		`SELECT state_json FROM assistant_chats WHERE user_id = ? AND scope = ?`,
		key.User, key.Scope,
	).Scan(&raw)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return []byte(raw), nil
}

func (s *sqlStore) Save(ctx context.Context, key host.Key, row []byte) error {
	_, err := s.db.W.ExecContext(
		ctx,
		`INSERT INTO assistant_chats (user_id, scope, state_json, updated_at)
		 VALUES (?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
		 ON CONFLICT(user_id, scope) DO UPDATE SET
		   state_json = excluded.state_json,
		   updated_at = excluded.updated_at`,
		key.User, key.Scope, string(row),
	)
	return err
}

func (s *sqlStore) Delete(ctx context.Context, key host.Key) error {
	_, err := s.db.W.ExecContext(
		ctx,
		`DELETE FROM assistant_chats WHERE user_id = ? AND scope = ?`,
		key.User, key.Scope,
	)
	return err
}
