package routes

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"

	"catalog-crud/entity"
	"catalog-crud/service"

	"github.com/heroiclabs/nakama-common/runtime"
)

// Handlers contains all RPC handlers
type Handlers struct {
	service *service.AlchemyService
}

// NewHandlers creates new RPC handlers
func NewHandlers(nk runtime.NakamaModule, db *sql.DB, logger runtime.Logger) *Handlers {
	return &Handlers{
		service: service.NewAlchemyService(nk, db, logger),
	}
}

// CreateAlchemyItemRPC adds a new alchemy item to a catalog
func (h *Handlers) CreateAlchemyItemRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req entity.CreateAlchemyItemRequest
	if payload == "" {
		payload = "{}"
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		logger.Error("Failed to unmarshal payload: %v, payload: %s", err, payload)
		return errorResponse(fmt.Sprintf("Invalid request payload: %v", err)), nil
	}

	item, err := h.service.CreateAlchemyItem(ctx, req)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	return successResponse(item), nil
}

// GetAlchemyItemsRPC retrieves all alchemy items for a catalog
func (h *Handlers) GetAlchemyItemsRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req struct {
		CatalogID string `json:"catalog_id"`
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		return errorResponse("Invalid request payload"), nil
	}

	items, err := h.service.GetAlchemyItems(ctx, req.CatalogID)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	return successResponse(items), nil
}

// GetAlchemyItemRPC retrieves a specific alchemy item from a catalog
func (h *Handlers) GetAlchemyItemRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req struct {
		CatalogID string `json:"catalog_id"`
		ItemID    string `json:"item_id"`
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		return errorResponse("Invalid request payload"), nil
	}

	item, err := h.service.GetAlchemyItem(ctx, req.CatalogID, req.ItemID)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	return successResponse(item), nil
}

// UpdateAlchemyItemRPC updates an existing alchemy item
func (h *Handlers) UpdateAlchemyItemRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req entity.UpdateAlchemyItemRequest
	if payload == "" {
		payload = "{}"
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		logger.Error("Failed to unmarshal update payload: %v, payload: %s", err, payload)
		return errorResponse(fmt.Sprintf("Invalid request payload: %v", err)), nil
	}
	
	// Log the received version for debugging
	logger.Info("UpdateAlchemyItemRPC: received version=%d, catalog_id=%s, item_id=%s", req.Version, req.CatalogID, req.ItemID)

	items, err := h.service.UpdateAlchemyItem(ctx, req)
	if err != nil {
		logger.Error("UpdateAlchemyItem failed: %v", err)
		return errorResponse(err.Error()), nil
	}

	return successResponse(items), nil
}

// DeleteAlchemyItemRPC removes an alchemy item from a catalog
func (h *Handlers) DeleteAlchemyItemRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req struct {
		CatalogID string `json:"catalog_id"`
		ItemID    string `json:"item_id"`
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		return errorResponse("Invalid request payload"), nil
	}

	err := h.service.DeleteAlchemyItem(ctx, req.CatalogID, req.ItemID)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	return successResponse(map[string]interface{}{"catalog_id": req.CatalogID, "item_id": req.ItemID, "deleted": true}), nil
}

// ListCatalogsRPC lists all catalog keys
func (h *Handlers) ListCatalogsRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req struct {
		Limit  int `json:"limit,omitempty"`
		Offset int `json:"offset,omitempty"`
	}
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		req.Limit, req.Offset = 10, 0
	}

	catalogs, total, err := h.service.ListCatalogs(ctx, req.Limit, req.Offset)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	return successResponse(map[string]interface{}{"catalogs": catalogs, "total": total, "limit": req.Limit, "offset": req.Offset}), nil
}

// SearchAlchemyItemsRPC searches alchemy items using indexed queries (including GIN indexes)
func (h *Handlers) SearchAlchemyItemsRPC(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, payload string) (string, error) {
	var req entity.SearchRequest
	if err := json.Unmarshal([]byte(payload), &req); err != nil {
		req.Limit, req.Offset = 10, 0
	}

	allItems, total, err := h.service.SearchAlchemyItems(ctx, req)
	if err != nil {
		return errorResponse(err.Error()), nil
	}

	// Apply pagination
	start, end := req.Offset, req.Offset+req.Limit
	if start > total {
		start = total
	}
	if end > total {
		end = total
	}
	var paginatedItems []entity.AlchemyItem
	if start < total {
		paginatedItems = allItems[start:end]
	}

	return successResponse(map[string]any{
		"items":  paginatedItems,
		"total":  total,
		"limit":  req.Limit,
		"offset": req.Offset,
	}), nil
}

// Helper functions for responses
func successResponse(data interface{}) string {
	response := entity.Response{Success: true, Data: data}
	json, _ := json.Marshal(response)
	return string(json)
}

func errorResponse(message string) string {
	response := entity.Response{Success: false, Error: message}
	json, _ := json.Marshal(response)
	return string(json)
}
