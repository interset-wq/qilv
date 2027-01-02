package storage

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"
)

// OrganizeMove records one successful file rename/move so it can be undone
// later. Position is the original execution order within the batch.
type OrganizeMove struct {
	Position        int
	OldPath         string
	NewPath         string
	OldRelativePath string
	NewRelativePath string
}

// OrganizeBatch is a persisted batch of successful file moves.
type OrganizeBatch struct {
	ID        int64
	Template  string
	CreatedAt time.Time
}

// CreateOrganizeBatch stores a completed batch of moves and returns its ID.
func (s *Store) CreateOrganizeBatch(
	ctx context.Context, template string, moves []OrganizeMove,
) (int64, error) {
	if len(moves) == 0 {
		return 0, errors.New("organize batch requires at least one move")
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `
INSERT INTO organize_batches(template, created_at) VALUES(?, ?)`,
		strings.TrimSpace(template), time.Now().UTC().Format(time.RFC3339Nano))
	if err != nil {
		return 0, err
	}
	batchID, err := result.LastInsertId()
	if err != nil {
		return 0, err
	}
	for index, move := range moves {
		oldPath := strings.TrimSpace(move.OldPath)
		newPath := strings.TrimSpace(move.NewPath)
		if oldPath == "" || newPath == "" || oldPath == newPath {
			return 0, errors.New("invalid organize move")
		}
		position := move.Position
		if position == 0 {
			position = index + 1
		}
		if _, err := tx.ExecContext(ctx, `
INSERT INTO organize_items(
  batch_id, position, old_path, new_path, old_relative, new_relative
) VALUES(?, ?, ?, ?, ?, ?)`,
			batchID, position, oldPath, newPath,
			strings.TrimSpace(move.OldRelativePath),
			strings.TrimSpace(move.NewRelativePath)); err != nil {
			return 0, err
		}
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return batchID, nil
}

// LatestUndoableOrganizeBatch returns the newest batch that still has pending
// moves. It returns sql.ErrNoRows when there is nothing to undo.
func (s *Store) LatestUndoableOrganizeBatch(ctx context.Context) (OrganizeBatch, error) {
	var batch OrganizeBatch
	var created string
	err := s.db.QueryRowContext(ctx, `
SELECT b.id, b.template, b.created_at
FROM organize_batches b
WHERE EXISTS (
  SELECT 1 FROM organize_items i
  WHERE i.batch_id = b.id AND i.undone = 0
)
ORDER BY b.id DESC LIMIT 1`).Scan(&batch.ID, &batch.Template, &created)
	if err != nil {
		return OrganizeBatch{}, err
	}
	batch.CreatedAt, _ = time.Parse(time.RFC3339Nano, created)
	return batch, nil
}

// OrganizeBatchMoves returns pending moves for a batch in reverse execution
// order so nested renames can be restored safely. Missing batch IDs return
// sql.ErrNoRows.
func (s *Store) OrganizeBatchMoves(ctx context.Context, batchID int64) ([]OrganizeMove, error) {
	if batchID <= 0 {
		return nil, sql.ErrNoRows
	}
	var exists int
	if err := s.db.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM organize_batches WHERE id = ?`, batchID).Scan(&exists); err != nil {
		return nil, err
	}
	if exists == 0 {
		return nil, sql.ErrNoRows
	}
	rows, err := s.db.QueryContext(ctx, `
SELECT position, old_path, new_path, old_relative, new_relative
FROM organize_items
WHERE batch_id = ? AND undone = 0
ORDER BY position DESC`, batchID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	moves := make([]OrganizeMove, 0)
	for rows.Next() {
		var move OrganizeMove
		if err := rows.Scan(
			&move.Position, &move.OldPath, &move.NewPath,
			&move.OldRelativePath, &move.NewRelativePath,
		); err != nil {
			return nil, err
		}
		moves = append(moves, move)
	}
	return moves, rows.Err()
}

// MarkOrganizeMoveUndone marks one move restored and closes the batch once no
// pending moves remain.
func (s *Store) MarkOrganizeMoveUndone(ctx context.Context, batchID int64, position int) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `
UPDATE organize_items SET undone = 1
WHERE batch_id = ? AND position = ? AND undone = 0`, batchID, position); err != nil {
		return err
	}
	var pending int
	if err := tx.QueryRowContext(ctx, `
SELECT COUNT(*) FROM organize_items
WHERE batch_id = ? AND undone = 0`, batchID).Scan(&pending); err != nil {
		return err
	}
	if pending == 0 {
		if _, err := tx.ExecContext(ctx, `
UPDATE organize_batches SET undone_at = ?
WHERE id = ? AND undone_at IS NULL`,
			time.Now().UTC().Format(time.RFC3339Nano), batchID); err != nil {
			return err
		}
	}
	return tx.Commit()
}
