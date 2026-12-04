package service

import (
	"context"
	"net/url"

	"github.com/go-gost/x/internal/connectionaudit"
)

func StartConnectionAuditReporter(ctx context.Context, panelAddr, secret string) error {
	host, _ := normalizeReportAddress(panelAddr)
	endpoint := url.URL{Scheme: "https", Host: host, Path: "/flow/upload/connections"}
	return connectionaudit.Start(ctx, endpoint.String(), secret)
}
