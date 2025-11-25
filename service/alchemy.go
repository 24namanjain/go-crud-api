package service

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"catalog-crud/entity"
	"catalog-crud/repo"

	"github.com/heroiclabs/nakama-common/runtime"
)

// AlchemyService handles business logic for alchemy items
type AlchemyService struct {
	repo   *repo.StorageRepo
	db     *sql.DB
	logger runtime.Logger
}

// NewAlchemyService creates a new alchemy service
func NewAlchemyService(nk runtime.NakamaModule, db *sql.DB, logger runtime.Logger) *AlchemyService {
	return &AlchemyService{
		repo:   repo.NewStorageRepo(nk),
		db:     db,
		logger: logger,
	}
}

// CreateAlchemyItem creates a new alchemy item in a catalog
func (s *AlchemyService) CreateAlchemyItem(ctx context.Context, req entity.CreateAlchemyItemRequest) (*entity.AlchemyItem, error) {
	if req.CatalogID == "" {
		return nil, fmt.Errorf("catalog_id is required")
	}
	if req.ItemID == "" {
		return nil, fmt.Errorf("item_id is required")
	}

	key := entity.KeyPrefix + req.CatalogID + entity.KeySuffix
	items, err := s.repo.ReadAlchemyItems(ctx, key)
	if err != nil {
		return nil, fmt.Errorf("failed to read alchemy items: %v", err)
	}

	// Check if item already exists
	for _, item := range items {
		if item.ItemID == req.ItemID {
			return nil, fmt.Errorf("alchemy item with this ID already exists in catalog")
		}
	}

	now := time.Now().UTC().Format(time.RFC3339)
	item := entity.AlchemyItem{
		ItemID:            req.ItemID,
		Version:           1, // Start with version 1
		Name:              req.Name,
		DisplayName:       req.DisplayName,
		Description:       req.Description,
		DisplayImage:      req.DisplayImage,
		AssetID:           req.AssetID,
		Linker:            req.Linker,
		Type:              req.Type,
		Enabled:           req.Enabled,
		MaxBalance:        req.MaxBalance,
		StartAt:           req.StartAt,
		EndAt:             req.EndAt,
		UpdatedAt:         now,
		Metadata:          req.Metadata,
		StringProperties:  req.StringProperties,
		NumericProperties: req.NumericProperties,
	}

	// Initialize empty maps if nil to prevent empty arrays in storage
	if item.Metadata == nil {
		item.Metadata = make(map[string]any)
	}
	if item.StringProperties == nil {
		item.StringProperties = make(map[string]string)
	}
	if item.NumericProperties == nil {
		item.NumericProperties = make(map[string]float64)
	}

	items = append(items, item)

	if err := s.repo.WriteAlchemyItems(ctx, key, items, ""); err != nil {
		return nil, fmt.Errorf("failed to create alchemy item: %v", err)
	}

	return &item, nil
}

// GetAlchemyItems retrieves all alchemy items for a catalog
func (s *AlchemyService) GetAlchemyItems(ctx context.Context, catalogID string) (entity.AlchemyItemList, error) {
	if catalogID == "" {
		return nil, fmt.Errorf("catalog_id is required")
	}
	key := entity.KeyPrefix + catalogID + entity.KeySuffix
	return s.repo.ReadAlchemyItems(ctx, key)
}

// GetAlchemyItem retrieves a specific alchemy item from a catalog
func (s *AlchemyService) GetAlchemyItem(ctx context.Context, catalogID, itemID string) (*entity.AlchemyItem, error) {
	if catalogID == "" || itemID == "" {
		return nil, fmt.Errorf("catalog_id and item_id are required")
	}
	key := entity.KeyPrefix + catalogID + entity.KeySuffix
	items, err := s.repo.ReadAlchemyItems(ctx, key)
	if err != nil {
		return nil, fmt.Errorf("failed to read alchemy items: %v", err)
	}
	if len(items) == 0 {
		return nil, fmt.Errorf("catalog not found")
	}
	for _, item := range items {
		if item.ItemID == itemID {
			return &item, nil
		}
	}
	return nil, fmt.Errorf("alchemy item not found")
}

// UpdateAlchemyItem updates an existing alchemy item with version checking (optimistic locking)
func (s *AlchemyService) UpdateAlchemyItem(ctx context.Context, req entity.UpdateAlchemyItemRequest) (entity.AlchemyItemList, error) {
	if req.CatalogID == "" || req.ItemID == "" {
		return nil, fmt.Errorf("catalog_id and item_id are required")
	}

	// Version is required for optimistic locking
	if req.Version <= 0 {
		s.logger.Error("UpdateAlchemyItem: version check failed - version=%d (must be > 0)", req.Version)
		return nil, fmt.Errorf("version is required and must be greater than 0. Current version: %d", req.Version)
	}

	s.logger.Info("UpdateAlchemyItem: starting update for catalog_id=%s, item_id=%s, version=%d", req.CatalogID, req.ItemID, req.Version)

	key := entity.KeyPrefix + req.CatalogID + entity.KeySuffix
	items, err := s.repo.ReadAlchemyItems(ctx, key)
	if err != nil {
		return nil, fmt.Errorf("failed to read alchemy items: %v", err)
	}
	if len(items) == 0 {
		return nil, fmt.Errorf("catalog not found")
	}

	found := false
	for i := range items {
		if items[i].ItemID == req.ItemID {
			found = true

			// Version check: reject if versions don't match (optimistic locking)
			s.logger.Info("Version check: item_id=%s, stored_version=%d, request_version=%d", req.ItemID, items[i].Version, req.Version)
			if items[i].Version != req.Version {
				s.logger.Error("Version mismatch: rejecting update. Request version=%d, stored version=%d", req.Version, items[i].Version)
				return nil, fmt.Errorf("version mismatch: expected version %d, but item has version %d. Please fetch the latest version and try again", req.Version, items[i].Version)
			}
			s.logger.Info("Version check passed: proceeding with update")

			// Apply updates
			if req.Name != nil {
				items[i].Name = *req.Name
			}
			if req.DisplayName != nil {
				items[i].DisplayName = *req.DisplayName
			}
			if req.Description != nil {
				items[i].Description = *req.Description
			}
			if req.DisplayImage != nil {
				items[i].DisplayImage = *req.DisplayImage
			}
			if req.AssetID != nil {
				items[i].AssetID = *req.AssetID
			}
			if req.Linker != nil {
				items[i].Linker = *req.Linker
			}
			if req.Type != nil {
				items[i].Type = *req.Type
			}
			if req.Enabled != nil {
				items[i].Enabled = *req.Enabled
			}
			if req.MaxBalance != nil {
				items[i].MaxBalance = *req.MaxBalance
			}
			if req.StartAt != nil {
				items[i].StartAt = *req.StartAt
			}
			if req.EndAt != nil {
				items[i].EndAt = *req.EndAt
			}
			if req.Metadata != nil {
				items[i].Metadata = req.Metadata
			}
			if req.StringProperties != nil {
				items[i].StringProperties = req.StringProperties
			}
			if req.NumericProperties != nil {
				items[i].NumericProperties = req.NumericProperties
			}

			// Increment version and update timestamp
			items[i].Version++
			items[i].UpdatedAt = time.Now().UTC().Format(time.RFC3339)
			break
		}
	}

	if !found {
		return nil, fmt.Errorf("alchemy item not found")
	}

	version, err := s.repo.GetVersion(ctx, key)
	if err != nil {
		return nil, fmt.Errorf("catalog not found")
	}

	if err := s.repo.WriteAlchemyItems(ctx, key, items, version); err != nil {
		return nil, fmt.Errorf("failed to update alchemy item: %v", err)
	}

	return items, nil
}

// DeleteAlchemyItem removes an alchemy item from a catalog
func (s *AlchemyService) DeleteAlchemyItem(ctx context.Context, catalogID, itemID string) error {
	if catalogID == "" || itemID == "" {
		return fmt.Errorf("catalog_id and item_id are required")
	}

	key := entity.KeyPrefix + catalogID + entity.KeySuffix
	items, err := s.repo.ReadAlchemyItems(ctx, key)
	if err != nil {
		return fmt.Errorf("failed to read alchemy items: %v", err)
	}
	if len(items) == 0 {
		return fmt.Errorf("catalog not found")
	}

	newItems := entity.AlchemyItemList{}
	found := false
	for _, item := range items {
		if item.ItemID != itemID {
			newItems = append(newItems, item)
		} else {
			found = true
		}
	}

	if !found {
		return fmt.Errorf("alchemy item not found")
	}

	version, err := s.repo.GetVersion(ctx, key)
	if err != nil {
		return fmt.Errorf("catalog not found")
	}

	if err := s.repo.WriteAlchemyItems(ctx, key, newItems, version); err != nil {
		return fmt.Errorf("failed to delete alchemy item: %v", err)
	}

	return nil
}

// ListCatalogs lists all catalog keys
func (s *AlchemyService) ListCatalogs(ctx context.Context, limit, offset int) ([]string, int, error) {
	if limit <= 0 {
		limit = 10
	}
	if offset < 0 {
		offset = 0
	}

	query := `SELECT DISTINCT key FROM storage WHERE collection = $1 AND key LIKE $2 ORDER BY key LIMIT $3 OFFSET $4`
	rows, err := s.db.QueryContext(ctx, query, entity.CollectionName, entity.KeyPrefix+"%"+entity.KeySuffix, limit, offset)
	if err != nil {
		return nil, 0, fmt.Errorf("failed to query catalogs: %v", err)
	}
	defer rows.Close()

	var catalogs []string
	for rows.Next() {
		var key string
		if err := rows.Scan(&key); err != nil {
			continue
		}
		catalogID := strings.TrimPrefix(key, entity.KeyPrefix)
		catalogID = strings.TrimSuffix(catalogID, entity.KeySuffix)
		catalogs = append(catalogs, catalogID)
	}

	var total int
	countQuery := `SELECT COUNT(DISTINCT key) FROM storage WHERE collection = $1 AND key LIKE $2`
	err = s.db.QueryRowContext(ctx, countQuery, entity.CollectionName, entity.KeyPrefix+"%"+entity.KeySuffix).Scan(&total)
	if err != nil {
		total = len(catalogs)
	}

	return catalogs, total, nil
}

// SearchAlchemyItems searches alchemy items using PostgreSQL JSONB operators and GIN indexes.
// All filtering happens in the database using indexes - no application-level filtering needed.
//
// How it works:
// 1. BTree index finds the catalog row(s) quickly
// 2. LATERAL join expands the JSONB items array (one row per item)
// 3. GIN indexes filter individual items based on search criteria
// 4. PostgreSQL returns only matching items
//
// Performance: O(log n) - stays fast even with thousands of items per catalog
func (s *AlchemyService) SearchAlchemyItems(ctx context.Context, req entity.SearchRequest) ([]entity.AlchemyItem, int, error) {
	// Set defaults for pagination
	if req.Limit <= 0 {
		req.Limit = 10
	}
	if req.Offset < 0 {
		req.Offset = 0
	}

	// STEP 1: Build conditions to find the catalog row (uses BTree index)
	// These conditions filter which storage rows to check
	// Example: WHERE collection = 'catalogs' AND key = 'catalog_test_alchemy'
	var conditions []string
	var args []any
	argIndex := 1

	// Always filter by collection and key pattern (uses idx_storage_catalog_alchemy BTree index)
	conditions = append(conditions, "s.collection = $"+fmt.Sprint(argIndex))
	args = append(args, entity.CollectionName)
	argIndex++

	conditions = append(conditions, "s.key LIKE $"+fmt.Sprint(argIndex))
	args = append(args, entity.KeyPrefix+"%"+entity.KeySuffix)
	argIndex++

	// If catalog_id specified, filter to that specific catalog
	if req.CatalogID != "" {
		conditions = append(conditions, "s.key = $"+fmt.Sprint(argIndex))
		args = append(args, entity.KeyPrefix+req.CatalogID+entity.KeySuffix)
		argIndex++
	}

	// STEP 2: Build conditions to filter individual items within the JSONB array
	// These use GIN indexes to quickly find matching items
	var itemConditions []string

	// Item ID search: Uses JSONB containment operator (@>) with GIN index
	// This finds rows containing the item_id before expanding the array
	if req.ItemID != "" {
		jsonbQuery := map[string]any{
			"items": []map[string]any{
				{"item_id": req.ItemID},
			},
		}
		jsonbBytes, _ := json.Marshal(jsonbQuery)
		// @> operator checks if JSONB contains this structure (uses idx_storage_item_id GIN index)
		conditions = append(conditions, fmt.Sprintf("s.value::jsonb @> $%d::jsonb", argIndex))
		args = append(args, string(jsonbBytes))
		argIndex++

		// Also filter at item level after expanding array (for precision when combined with other filters)
		itemConditions = append(itemConditions, fmt.Sprintf("item->>'item_id' = $%d", argIndex))
		args = append(args, req.ItemID)
		argIndex++
	}

	if req.Name != "" {
		// Case-insensitive search using ILIKE
		itemConditions = append(itemConditions, fmt.Sprintf("LOWER(item->>'name') LIKE LOWER($%d)", argIndex))
		args = append(args, "%"+req.Name+"%")
		argIndex++
	}

	if req.Type != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->>'type' = $%d", argIndex))
		args = append(args, req.Type)
		argIndex++
	}

	if req.Enabled != nil {
		itemConditions = append(itemConditions, fmt.Sprintf("(item->>'enabled')::boolean = $%d", argIndex))
		args = append(args, *req.Enabled)
		argIndex++
	}

	if req.Linker != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->>'linker' = $%d", argIndex))
		args = append(args, req.Linker)
		argIndex++
	}

	// Metadata filters (season, tier)
	if req.Season != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->'metadata'->>'season' = $%d", argIndex))
		args = append(args, req.Season)
		argIndex++
	}

	if req.Tier != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->'metadata'->>'tier' = $%d", argIndex))
		args = append(args, req.Tier)
		argIndex++
	}

	// String properties filters (rarity, category, school)
	if req.Rarity != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->'string_properties'->>'rarity' = $%d", argIndex))
		args = append(args, req.Rarity)
		argIndex++
	}

	if req.Category != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->'string_properties'->>'category' = $%d", argIndex))
		args = append(args, req.Category)
		argIndex++
	}

	if req.School != "" {
		itemConditions = append(itemConditions, fmt.Sprintf("item->'string_properties'->>'school' = $%d", argIndex))
		args = append(args, req.School)
		argIndex++
	}

	// Numeric properties filters (base_value, toxicity_level)
	if req.MinBaseValue != nil {
		itemConditions = append(itemConditions, fmt.Sprintf("(item->'numeric_properties'->>'base_value')::numeric >= $%d", argIndex))
		args = append(args, *req.MinBaseValue)
		argIndex++
	}

	if req.MaxBaseValue != nil {
		itemConditions = append(itemConditions, fmt.Sprintf("(item->'numeric_properties'->>'base_value')::numeric <= $%d", argIndex))
		args = append(args, *req.MaxBaseValue)
		argIndex++
	}

	if req.MinToxicity != nil {
		itemConditions = append(itemConditions, fmt.Sprintf("(item->'numeric_properties'->>'toxicity_level')::numeric >= $%d", argIndex))
		args = append(args, *req.MinToxicity)
		argIndex++
	}

	if req.MaxToxicity != nil {
		itemConditions = append(itemConditions, fmt.Sprintf("(item->'numeric_properties'->>'toxicity_level')::numeric <= $%d", argIndex))
		args = append(args, *req.MaxToxicity)
		argIndex++
	}

	// STEP 3: Build the final SQL query
	// The query:
	// - Finds catalog rows using BTree index (conditions)
	// - Expands JSONB items array into individual rows (LATERAL join)
	// - Filters items using GIN indexes (itemConditions)
	// - Applies pagination at database level (LIMIT/OFFSET)
	baseWhere := strings.Join(conditions, " AND ")
	var itemWhere string
	if len(itemConditions) > 0 {
		itemWhere = " AND " + strings.Join(itemConditions, " AND ")
	}

	// LATERAL join explanation:
	// - jsonb_array_elements() takes the items array from each row
	// - Creates one output row per array element
	// - Example: Row with [item1, item2, item3] becomes 3 rows (item1, item2, item3)
	query := fmt.Sprintf(`
		SELECT item::text
		FROM storage s,
		LATERAL jsonb_array_elements(s.value::jsonb->'items') AS item
		WHERE %s%s
		ORDER BY item->>'item_id'
		LIMIT $%d OFFSET $%d
	`, baseWhere, itemWhere, argIndex, argIndex+1)
	args = append(args, req.Limit, req.Offset)

	// STEP 4: Execute query - PostgreSQL uses indexes automatically
	rows, err := s.db.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, 0, fmt.Errorf("failed to search alchemy items: %v", err)
	}
	defer rows.Close()

	// STEP 5: Unmarshal results from JSONB
	// Each row contains one item as JSON text, we convert it to AlchemyItem struct
	var allItems []entity.AlchemyItem
	for rows.Next() {
		var itemJSON string
		if err := rows.Scan(&itemJSON); err != nil {
			continue
		}

		var item entity.AlchemyItem
		if err := json.Unmarshal([]byte(itemJSON), &item); err != nil {
			continue
		}
		allItems = append(allItems, item)
	}

	// STEP 6: Get total count for pagination (same query but COUNT instead of SELECT)
	// This tells the client how many total items match (for pagination UI)
	countArgs := args[:len(args)-2] // Remove LIMIT and OFFSET args
	countQuery := fmt.Sprintf(`
		SELECT COUNT(*)
		FROM storage s,
		LATERAL jsonb_array_elements(s.value::jsonb->'items') AS item
		WHERE %s%s
	`, baseWhere, itemWhere)

	var total int
	err = s.db.QueryRowContext(ctx, countQuery, countArgs...).Scan(&total)
	if err != nil {
		// If count fails, use length of results as fallback
		total = len(allItems)
	}

	return allItems, total, nil
}
