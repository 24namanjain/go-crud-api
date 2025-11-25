FROM heroiclabs/nakama-pluginbuilder:3.28.0 AS builder

ENV GO111MODULE on
ENV CGO_ENABLED 1

WORKDIR /backend
COPY . .

# Build the plugin (matching working project structure)
RUN go build --trimpath --buildmode=plugin -o ./main.so

FROM heroiclabs/nakama:3.28.0

COPY --from=builder /backend/main.so /nakama/data/modules/

