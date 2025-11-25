package main

import (
	"context"
	"database/sql"

	"catalog-crud/repo"
	"catalog-crud/routes"

	"github.com/heroiclabs/nakama-common/runtime"
)

// InitModule initializes the Nakama module
func InitModule(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, initializer runtime.Initializer) error {
	logger.Info("Alchemy Catalog CRUD Module initialized!")

	// Create indexes on PostgreSQL for efficient searching
	if err := repo.CreateIndexes(ctx, db, logger); err != nil {
		logger.Error("Failed to create indexes: %v", err)
		return err
	}

	// Initialize handlers
	handlers := routes.NewHandlers(nk, db, logger)

	// Register RPC functions
	initializer.RegisterRpc("create_alchemy_item", handlers.CreateAlchemyItemRPC)
	initializer.RegisterRpc("get_alchemy_items", handlers.GetAlchemyItemsRPC)
	initializer.RegisterRpc("get_alchemy_item", handlers.GetAlchemyItemRPC)
	initializer.RegisterRpc("update_alchemy_item", handlers.UpdateAlchemyItemRPC)
	initializer.RegisterRpc("delete_alchemy_item", handlers.DeleteAlchemyItemRPC)
	initializer.RegisterRpc("list_catalogs", handlers.ListCatalogsRPC)
	initializer.RegisterRpc("search_alchemy_items", handlers.SearchAlchemyItemsRPC)

	logger.Info("All alchemy RPC functions registered")
	return nil
}
