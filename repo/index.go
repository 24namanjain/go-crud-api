package repo

import (
	"context"
	"database/sql"
	"fmt"

	"catalog-crud/entity"

	"github.com/heroiclabs/nakama-common/runtime"
)

// CreateIndexes creates PostgreSQL indexes for efficient searching
func CreateIndexes(ctx context.Context, db *sql.DB, logger runtime.Logger) error {
	// PostgreSQL CREATE INDEX WHERE clauses don't support parameterized queries
	// Use fmt.Sprintf to embed values directly (safe since these are constants)
	indexPattern := entity.KeyPrefix + "%" + entity.KeySuffix
	_, err := db.ExecContext(ctx, fmt.Sprintf(`
		CREATE INDEX IF NOT EXISTS idx_storage_catalog_alchemy 
		ON storage (collection, key) 
		WHERE collection = '%s' AND key LIKE '%s'
	`, entity.CollectionName, indexPattern))
	if err != nil {
		return fmt.Errorf("failed to create catalog_alchemy index: %v", err)
	}

	// GIN index for general JSONB operations (path queries, containment, etc.)
	// Supports: ->, ->>, @>, numeric comparisons on extracted values
	// Note: value column is TEXT, so we need double parentheses for functional index cast
	_, err = db.ExecContext(ctx, fmt.Sprintf(`
		CREATE INDEX IF NOT EXISTS idx_storage_value_gin 
		ON storage USING GIN ((value::jsonb))
		WHERE collection = '%s'
	`, entity.CollectionName))
	if err != nil {
		return fmt.Errorf("failed to create GIN index: %v", err)
	}

	// GIN index specifically for item_id containment queries (optimized for SearchAlchemyItems)
	// Uses the same value::jsonb but with a more specific WHERE clause for better selectivity
	_, err = db.ExecContext(ctx, fmt.Sprintf(`
		CREATE INDEX IF NOT EXISTS idx_storage_item_id 
		ON storage USING GIN ((value::jsonb))
		WHERE collection = '%s' AND key LIKE '%s'
	`, entity.CollectionName, indexPattern))
	if err != nil {
		return fmt.Errorf("failed to create item_id index: %v", err)
	}

	logger.Info("Database indexes created successfully")
	return nil
}
