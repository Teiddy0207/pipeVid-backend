package view

import (
	"context"
	_ "embed"
	"fmt"
	"time"

	"github.com/evrone/go-clean-template/internal/entity"
	"github.com/redis/go-redis/v9"
)

//go:embed record_ticketed_view.lua
var recordTicketedViewSource string

var recordTicketedViewScript = redis.NewScript(recordTicketedViewSource)

// RecordTicketedView consumes a valid ticket and processes the view in one
// Redis call. The caller must check playback access first. The direct database
// control variant continues to use its own recording path.
func (r *Repo) RecordTicketedView(ctx context.Context, videoID, ticket, userID, clientIP, userAgent string, minWatch time.Duration) (bool, error) {
	if r.directDB {
		if err := r.RedeemViewTicket(ctx, ticket, videoID, minWatch); err != nil {
			return false, err
		}
		recorded, _, err := r.RecordView(ctx, videoID, userID, clientIP, userAgent)
		return recorded, err
	}
	if r.Redis == nil || r.Redis.Client == nil || ticket == "" {
		return false, entity.ErrViewTicketInvalid
	}

	now := time.Now()
	keys := []string{
		viewTicketKey(ticket),
		fmt.Sprintf("view_dedup:%s:%s", videoID, ViewerID(userID, clientIP, userAgent)),
		fmt.Sprintf("view_ip:%s:%s", videoID, clientIP),
		"video_views:" + videoID,
		trendingKey(now),
	}
	ipLimit := 0
	if userID == "" && !r.ipCapDisabled {
		ipLimit = maxViewsPerIPPerHour
	}
	result, err := recordTicketedViewScript.Run(ctx, r.Redis.Client, keys,
		videoID, now.UnixMilli(), minWatch.Milliseconds(),
		int64(DedupWindow/time.Second), ipLimit, int64(time.Hour/time.Second), int64(trendingKeyTTL/time.Second),
	).Int64()
	if err != nil {
		return false, fmt.Errorf("ViewRepo - RecordTicketedView: %w", err)
	}
	switch result {
	case -2:
		return false, entity.ErrViewTicketTooEarly
	case -1:
		return false, entity.ErrViewTicketInvalid
	case 0:
		return false, nil
	case 1:
		return true, nil
	default:
		return false, fmt.Errorf("ViewRepo - RecordTicketedView: unexpected result %d", result)
	}
}
