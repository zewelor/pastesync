FROM --platform=$BUILDPLATFORM golang:1.27.5-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c AS base
ENV GOTOOLCHAIN=local

FROM --platform=$BUILDPLATFORM golangci/golangci-lint:v2.15.0@sha256:fbfcfd12a6f8d7f1b97b3362ca80fc2a244d46863148c73cb88e7793af96c481 AS lint

FROM base AS deps
WORKDIR /src
COPY go.mod ./
RUN go mod download

# BuildKit cache mounts (e.g. --mount=type=cache,target=/go/pkg/mod and
# /root/.cache/go-build) are deliberately omitted: go.mod has no external
# dependencies and the COPY go.mod + go mod download layer already caches
# correctly. Revisit this decision if external dependencies are added.
FROM deps AS validate
COPY --from=lint /usr/bin/golangci-lint /usr/bin/golangci-lint
COPY .golangci.yml ./
COPY main.go main_test.go ./
COPY web ./web
RUN go mod tidy -diff
RUN CGO_ENABLED=0 golangci-lint run ./...
RUN CGO_ENABLED=0 go test -buildvcs=false -trimpath ./...
RUN CGO_ENABLED=0 go build -buildvcs=false -trimpath ./...

FROM deps AS build
ARG TARGETOS
ARG TARGETARCH
COPY main.go ./
COPY web ./web
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -buildvcs=false -trimpath -ldflags='-s -w' -o /out/pastesync ./

FROM scratch
USER 65532:65532
WORKDIR /app
COPY --from=build /out/pastesync /app/pastesync
EXPOSE 8080
ENTRYPOINT ["/app/pastesync"]
