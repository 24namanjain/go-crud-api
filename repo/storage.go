package repo

import (
	"context"
	"encoding/json"
	"fmt"

	"catalog-crud/entity"

	"github.com/heroiclabs/nakama-common/runtime"
)

// StorageRepo handles all storage operations
type StorageRepo struct {
	nk runtime.NakamaModule
}

// NewStorageRepo creates a new storage repository
func NewStorageRepo(nk runtime.NakamaModule) *StorageRepo {
	return &StorageRepo{nk: nk}
}

// ReadAlchemyItems reads alchemy items from storage
func (r *StorageRepo) ReadAlchemyItems(ctx context.Context, key string) (entity.AlchemyItemList, error) {
	objects, err := r.nk.StorageRead(ctx, []*runtime.StorageRead{{Collection: entity.CollectionName, Key: key}})

	if err != nil {
		return nil, err
	}
	if len(objects) == 0 {
		return entity.AlchemyItemList{}, nil
	}
	var catalogData map[string]any
	if err := json.Unmarshal([]byte(objects[0].Value), &catalogData); err != nil {
		// Try direct unmarshal for backward compatibility
		var items entity.AlchemyItemList
		if err2 := json.Unmarshal([]byte(objects[0].Value), &items); err2 == nil {
			return items, nil
		}
		return nil, err
	}
	var items entity.AlchemyItemList
	if itemsData, ok := catalogData["items"].([]any); ok {
		if len(itemsData) == 0 {
			// Return empty list, not nil
			return entity.AlchemyItemList{}, nil
		}
		itemsBytes, _ := json.Marshal(itemsData)
		json.Unmarshal(itemsBytes, &items)
	}
	return items, nil
}

// WriteAlchemyItems writes alchemy items to storage
func (r *StorageRepo) WriteAlchemyItems(ctx context.Context, key string, items entity.AlchemyItemList, version string) error {
	// Ensure we always have a valid JSON object, even if items is empty
	catalogData := map[string]any{
		"items": items,
	}
	itemsJSON, err := json.Marshal(catalogData)
	if err != nil {
		return fmt.Errorf("failed to marshal catalog data: %v", err)
	}

	writeReq := &runtime.StorageWrite{
		Collection:      entity.CollectionName,
		Key:             key,
		Value:           string(itemsJSON),
		UserID:          "00000000-0000-0000-0000-000000000000", // System user ID for admin writes
		PermissionRead:  1,
		PermissionWrite: 1,
	}
	if version != "" {
		writeReq.Version = version
	}
	_, err = r.nk.StorageWrite(ctx, []*runtime.StorageWrite{writeReq})
	if err != nil {
		return fmt.Errorf("storage write failed: %v", err)
	}
	return nil
}

// GetVersion gets the version of a storage object
func (r *StorageRepo) GetVersion(ctx context.Context, key string) (string, error) {
	objects, err := r.nk.StorageRead(ctx, []*runtime.StorageRead{{Collection: entity.CollectionName, Key: key}})
	if err != nil || len(objects) == 0 {
		return "", err
	}
	return objects[0].Version, nil
}
