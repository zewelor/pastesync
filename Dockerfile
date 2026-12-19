FROM --platform=$BUILDPLATFORM golang:1.27.4-trixie@sha256:0265811751813d84b20ece57dc7af6c2f9832595c5e8dc3d138f05aca9f9bf28 AS base
ENV GOTOOLCHAIN=local

FROM --platform=$BUILDPLATFORM golangci/golangci-lint:v2.16.0@sha256:8e228091f8898f4c47250baee41ec2a45efe3a4e8d34872a3d041b05ce86ff93 AS lint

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
