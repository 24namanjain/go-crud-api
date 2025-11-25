package entity

// Constants for Nakama Storage
const (
	CollectionName = "catalogs"
	KeyPrefix      = "catalog_"
	KeySuffix      = "_alchemy"
)

// AlchemyItem represents a potion, ingredient, or recipe item
type AlchemyItem struct {
	ItemID            string             `json:"item_id"`
	Version           int                `json:"version"`
	Name              string             `json:"name"`
	DisplayName       string             `json:"display_name"`
	Description       string             `json:"description"`
	DisplayImage      string             `json:"display_image"`
	AssetID           string             `json:"asset_id"`
	Linker            string             `json:"linker"`
	Type              string             `json:"type"` // "potion", "ingredient", "recipe", "oil", "bomb"
	Enabled           bool               `json:"enabled"`
	MaxBalance        int                `json:"max_balance"`
	StartAt           string             `json:"start_at"`
	EndAt             string             `json:"end_at"`
	UpdatedAt         string             `json:"updated_at"`
	Metadata          map[string]any     `json:"metadata"`           // season, tier, toxicity, duration, effects
	StringProperties  map[string]string  `json:"string_properties"`  // rarity, category, school
	NumericProperties map[string]float64 `json:"numeric_properties"` // base_value, toxicity_level, duration_seconds
}

// AlchemyItemList represents the array of alchemy items stored under a catalog key
type AlchemyItemList []AlchemyItem

// CreateAlchemyItemRequest represents the request to add an alchemy item to a catalog
type CreateAlchemyItemRequest struct {
	CatalogID         string                 `json:"catalog_id"`
	ItemID            string                 `json:"item_id"`
	Name              string                 `json:"name"`
	DisplayName       string                 `json:"display_name"`
	Description       string                 `json:"description"`
	DisplayImage      string                 `json:"display_image"`
	AssetID           string                 `json:"asset_id"`
	Linker            string                 `json:"linker"`
	Type              string                 `json:"type"`
	Enabled           bool                   `json:"enabled"`
	MaxBalance        int                    `json:"max_balance"`
	StartAt           string                 `json:"start_at"`
	EndAt             string                 `json:"end_at"`
	Metadata          map[string]interface{} `json:"metadata"`
	StringProperties  map[string]string      `json:"string_properties"`
	NumericProperties map[string]float64     `json:"numeric_properties"`
}

// UpdateAlchemyItemRequest represents the request to update an alchemy item
type UpdateAlchemyItemRequest struct {
	CatalogID         string                 `json:"catalog_id"`
	ItemID            string                 `json:"item_id"`
	Version           int                    `json:"version"` // Required: current version of the item (for optimistic locking)
	Name              *string                `json:"name,omitempty"`
	DisplayName       *string                `json:"display_name,omitempty"`
	Description       *string                `json:"description,omitempty"`
	DisplayImage      *string                `json:"display_image,omitempty"`
	AssetID           *string                `json:"asset_id,omitempty"`
	Linker            *string                `json:"linker,omitempty"`
	Type              *string                `json:"type,omitempty"`
	Enabled           *bool                  `json:"enabled,omitempty"`
	MaxBalance        *int                   `json:"max_balance,omitempty"`
	StartAt           *string                `json:"start_at,omitempty"`
	EndAt             *string                `json:"end_at,omitempty"`
	Metadata          map[string]interface{} `json:"metadata,omitempty"`
	StringProperties  map[string]string      `json:"string_properties,omitempty"`
	NumericProperties map[string]float64     `json:"numeric_properties,omitempty"`
}

// SearchRequest represents search parameters
type SearchRequest struct {
	CatalogID    string   `json:"catalog_id,omitempty"`
	ItemID       string   `json:"item_id,omitempty"`
	Name         string   `json:"name,omitempty"`
	Type         string   `json:"type,omitempty"`
	Enabled      *bool    `json:"enabled,omitempty"`
	Linker       string   `json:"linker,omitempty"`
	Season       string   `json:"season,omitempty"`
	Tier         string   `json:"tier,omitempty"`
	Rarity       string   `json:"rarity,omitempty"`
	Category     string   `json:"category,omitempty"`
	School       string   `json:"school,omitempty"` // alchemy school (e.g., "combat", "signs", "general")
	MinBaseValue *float64 `json:"min_base_value,omitempty"`
	MaxBaseValue *float64 `json:"max_base_value,omitempty"`
	MinToxicity  *float64 `json:"min_toxicity,omitempty"`
	MaxToxicity  *float64 `json:"max_toxicity,omitempty"`
	Limit        int      `json:"limit,omitempty"`
	Offset       int      `json:"offset,omitempty"`
}

// Response wrapper
type Response struct {
	Success bool        `json:"success"`
	Data    interface{} `json:"data,omitempty"`
	Error   string      `json:"error,omitempty"`
}
