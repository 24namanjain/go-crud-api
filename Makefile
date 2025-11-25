# Alchemy Catalog CRUD API Makefile

.PHONY: help build start stop test clean logs status build-and-up restart

help: ## Show this help message
	@echo "Catalog CRUD API - Available Commands:"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

build: ## Build the Go module (using Docker multi-stage build)
	@echo "🔨 Building Nakama image with module..."
	@docker compose build nakama
	@echo "✅ Build complete - module is baked into the image"

clean: ## Clean build artifacts
	@rm -f modules/main.so
	@echo "✅ Cleaned build artifacts"

up: ## Start Nakama and database
	@echo "🚀 Starting Nakama and database..."
	@docker compose up -d
	@echo "✅ Services started"
	@echo "📊 Nakama API: http://localhost:7350"
	@echo "📊 Nakama Console: http://localhost:7351 (admin/nakama123)"
	@echo "🗄️  Database: localhost:5433"

down: ## Stop Nakama and database
	@echo "🛑 Stopping services..."
	@docker compose down
	@echo "✅ Services stopped"

logs: ## View Nakama logs
	@echo "📋 Viewing Nakama logs..."
	@docker compose logs -f nakama

build-and-up: build up ## Build module and start services

restart: down build up ## Restart all services

test: ## Run all tests using unified test runner
	@chmod +x test/run-tests.sh
	@./test/run-tests.sh 7

test-crud: ## Run CRUD operations test
	@chmod +x test/run-tests.sh
	@./test/run-tests.sh 1

test-search: ## Run search operations test
	@chmod +x test/run-tests.sh
	@./test/run-tests.sh 2

test-indexes: ## Run index tests (creation, usage, statistics)
	@chmod +x test/run-tests.sh test/prepare-test-data.sh
	@./test/run-tests.sh 3,4,5

prepare-data: ## Prepare test data for index tests
	@chmod +x test/prepare-test-data.sh
	@./test/prepare-test-data.sh

generate-stats: ## Generate index performance statistics (prepares large dataset and shows index impact)
	@chmod +x test/generate-index-stats.sh
	@./test/generate-index-stats.sh

stats: generate-stats ## Alias for generate-stats

status: ## Check service status
	@echo "📊 Service status:"
	@docker compose ps
