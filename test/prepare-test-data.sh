#!/bin/bash

# Pre-test Data Preparation Script
# Creates test data to ensure indexes can be tested

set +e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

BASE_URL="http://localhost:7350/v2"
API_KEY="defaultkey"

print_info() {
    echo -e "${CYAN}ℹ️  $1${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

get_auth_token() {
    local user_id="${1:-prep-test-$(date +%s)}"
    TOKEN=$(curl -s -X POST "${BASE_URL}/account/authenticate/custom" \
        -H "Authorization: Basic $(echo -n "${API_KEY}:" | base64)" \
        -H "Content-Type: application/json" \
        -d "{\"id\":\"${user_id}\",\"create\":true}" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
    
    if [ -z "$TOKEN" ]; then
        return 1
    fi
    echo "$TOKEN"
}

create_test_catalog() {
    local catalog_id="$1"
    local token="$2"
    local count="${3:-10}"
    
    print_info "Creating $count items in catalog '$catalog_id'..."
    
    local created=0
    local skipped=0
    
    # Witcher 3 inspired alchemy items
    local items=(
        "SWALLOW:Swallow Potion:Restores vitality over time:potion:combat:common:50:20"
        "THUNDERBOLT:Thunderbolt:Increases attack power:potion:combat:common:75:25"
        "TAWNY_OWL:Tawny Owl:Regenerates stamina:potion:signs:common:40:15"
        "BLIZZARD:Blizzard:Slows time when health is low:potion:combat:rare:100:35"
        "WHITE_HONEY:White Honey:Neutralizes toxicity:potion:general:common:0:0"
        "GOLDEN_ORIOLE:Golden Oriole:Provides poison resistance:potion:combat:uncommon:60:20"
        "CAT:Cat:Enhances vision in darkness:potion:general:common:30:10"
        "FULL_MOON:Full Moon:Increases max vitality:potion:combat:rare:120:40"
        "PETRI_PHILTER:Petri's Philter:Strengthens signs:potion:signs:uncommon:80:25"
        "MARRIBLADE:Maribor Forest:Accelerates adrenaline gain:potion:combat:uncommon:70:22"
        "DWARVEN_SPIRIT:Dwarven Spirit:Alchemy ingredient:ingredient:general:common:10:0"
        "WHITE_MYRTLE:White Myrtle:Alchemy ingredient:ingredient:general:common:5:0"
        "MANDRAKE_ROOT:Mandrake Root:Alchemy ingredient:ingredient:general:uncommon:15:0"
        "HONEYSUCKLE:Honeysuckle:Alchemy ingredient:ingredient:general:common:8:0"
        "WOLFS_ALOE:Wolf's Aloe:Alchemy ingredient:ingredient:general:rare:20:0"
        "DEVILS_PUFFBALL:Devil's Puffball:Alchemy bomb:bomb:combat:uncommon:90:30"
        "DRAGON_DREAM:Dragon's Dream:Alchemy bomb:bomb:combat:rare:110:35"
        "SAMUM:Samum:Alchemy bomb:bomb:combat:uncommon:85:28"
        "DANCING_STAR:Dancing Star:Alchemy bomb:bomb:combat:common:70:20"
        "GRAPESHOT:Grapeshot:Alchemy bomb:bomb:combat:common:60:18"
    )
    
    # Create items
    for i in $(seq 1 $count); do
        local item_data="${items[$((RANDOM % ${#items[@]}))]}"
        IFS=':' read -r item_id name desc type school rarity base_val toxicity <<< "$item_data"
        
        # Add unique suffix to avoid duplicates
        local unique_id="${item_id}_${catalog_id}_${i}"
        
        RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/create_alchemy_item?unwrap" \
            -H "Authorization: Bearer ${token}" \
            -H "Content-Type: application/json" \
            -d "{
                \"catalog_id\": \"${catalog_id}\",
                \"item_id\": \"${unique_id}\",
                \"name\": \"${name} ${i}\",
                \"display_name\": \"${name}\",
                \"description\": \"${desc}\",
                \"type\": \"${type}\",
                \"enabled\": true,
                \"max_balance\": 1000,
                \"start_at\": \"2025-01-01T00:00:00Z\",
                \"end_at\": \"2026-12-31T23:59:59Z\",
                \"metadata\": {
                    \"season\": \"2025\",
                    \"tier\": \"test\"
                },
                \"string_properties\": {
                    \"school\": \"${school}\",
                    \"rarity\": \"${rarity}\",
                    \"category\": \"${type}\"
                },
                \"numeric_properties\": {
                    \"base_value\": ${base_val},
                    \"toxicity_level\": ${toxicity}
                }
            }")
        
        if echo "$RESPONSE" | grep -q '"success":true'; then
            created=$((created + 1))
        elif echo "$RESPONSE" | grep -q "already exists"; then
            skipped=$((skipped + 1))
        fi
    done
    
    print_success "Created $created items, skipped $skipped duplicates in catalog '$catalog_id'"
    return 0
}

main() {
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}📦 Preparing Test Data${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
    
    # Check services
    if ! docker compose ps | grep -q "nakama.*healthy"; then
        echo -e "${RED}❌ Nakama service is not running${NC}"
        exit 1
    fi
    
    # Get auth token
    TOKEN=$(get_auth_token "prep-data")
    if [ -z "$TOKEN" ]; then
        echo -e "${RED}❌ Authentication failed${NC}"
        exit 1
    fi
    
    # Create test catalogs with data
    print_info "Creating test catalogs with alchemy items..."
    
    # Main test catalog - create more items to ensure index usage
    create_test_catalog "test-catalog" "$TOKEN" 50
    
    # Additional catalogs for variety
    create_test_catalog "witcher-catalog" "$TOKEN" 30
    create_test_catalog "alchemy-catalog" "$TOKEN" 25
    create_test_catalog "index-test" "$TOKEN" 20
    
    # Verify data was created
    print_info "Verifying data..."
    VERIFY_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/get_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${TOKEN}" \
        -H "Content-Type: application/json" \
        -d '{"catalog_id": "test-catalog"}')
    
    ITEM_COUNT=$(echo "$VERIFY_RESPONSE" | jq -r '.data | length' 2>/dev/null || echo "0")
    
    if [ "$ITEM_COUNT" -gt "0" ]; then
        print_success "Test data prepared: $ITEM_COUNT items in test-catalog"
        echo ""
        return 0
    else
        echo -e "${YELLOW}⚠️  No items found in test-catalog${NC}"
        return 1
    fi
}

main "$@"

