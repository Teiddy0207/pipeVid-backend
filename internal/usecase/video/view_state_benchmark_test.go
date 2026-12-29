package video_test

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/evrone/go-clean-template/internal/entity"
	"github.com/evrone/go-clean-template/internal/repo/persistent/pgtest"
	persistvideo "github.com/evrone/go-clean-template/internal/repo/persistent/video"
	redispkg "github.com/evrone/go-clean-template/pkg/redis"
	"github.com/google/uuid"
	"github.com/redis/go-redis/v9"
	"github.com/stretchr/testify/require"
)

type cachedViewState struct {
	UserID     string                 `json:"owner"`
	Status     entity.VideoStatus     `json:"status"`
	Visibility entity.VideoVisibility `json:"visibility"`
	Views      int64                  `json:"views"`
}

type benchmarkViewCache struct {
	client *redis.Client
	videos *persistvideo.Repo
	prefix string
}

func (c benchmarkViewCache) get(ctx context.Context, id string) (entity.Video, error) {
	key := c.prefix + id
	data, err := c.client.Get(ctx, key).Bytes()
	if err == nil {
		var state cachedViewState
		if json.Unmarshal(data, &state) == nil {
			return entity.Video{
				ID: id, UserID: state.UserID, Status: state.Status,
				Visibility: state.Visibility, Views: state.Views,
			}, nil
		}
	}

	video, err := c.videos.GetViewState(ctx, id)
	if err != nil {
		return entity.Video{}, err
	}
	state := cachedViewState{
		UserID: video.UserID, Status: video.Status, Visibility: video.Visibility, Views: video.Views,
	}
	data, err = json.Marshal(state)
	if err == nil {
		// Fixture rows do not change. Production cache invalidation and view
		// synchronization are outside this lookup-only benchmark.
		_ = c.client.Set(ctx, key, data, 15*time.Minute).Err()
	}
	return video, nil
}

// BenchmarkViewStateLookup compares the current SQL lookup with a warm Redis
// snapshot of the same fields. It excludes request, ticket and counter work.
// Set TEST_PG_URL and TEST_REDIS_ADDR to isolated test services.
func BenchmarkViewStateLookup(b *testing.B) {
	redisAddr := os.Getenv("TEST_REDIS_ADDR")
	if redisAddr == "" {
		b.Skip("TEST_REDIS_ADDR not set; skipping Redis lookup benchmark")
	}

	ctx := context.Background()
	pg := pgtest.New(b)
	videos := persistvideo.New(pg)
	rdb, err := redispkg.New(redisAddr, "", 0)
	require.NoError(b, err)
	b.Cleanup(func() { _ = rdb.Close() })
	cache := benchmarkViewCache{
		client: rdb.Client, videos: videos, prefix: "bench:view-state:" + uuid.NewString() + ":",
	}
	const fixtureSize = 50
	ids := make([]string, 0, fixtureSize)
	keys := make([]string, 0, fixtureSize)
	b.Cleanup(func() {
		if len(keys) > 0 {
			_ = rdb.Client.Del(ctx, keys...).Err()
		}
	})
	ownerID := pgtest.User(b, pg)
	now := time.Now().UTC()
	for i := 0; i < fixtureSize; i++ {
		f := entity.Video{
			ID: uuid.NewString(), UserID: ownerID, Title: fmt.Sprintf("fixture %d", i),
			Status: entity.VideoStatusComplete, Visibility: entity.VideoVisibilityPublic,
			Views: int64(i * 100), CreatedAt: now, UpdatedAt: now,
		}
		require.NoError(b, videos.Store(ctx, &f))
		ids = append(ids, f.ID)
		keys = append(keys, cache.prefix+f.ID)
		want, err := videos.GetViewState(ctx, f.ID)
		require.NoError(b, err)
		cold, err := cache.get(ctx, f.ID)
		require.NoError(b, err)
		require.Equal(b, want, cold)
		require.NoError(b, rdb.Client.Get(ctx, cache.prefix+f.ID).Err())
		warm, err := cache.get(ctx, f.ID)
		require.NoError(b, err)
		require.Equal(b, want, warm)
	}

	lookupCases := []struct {
		name string
		load func(context.Context, string) (entity.Video, error)
	}{
		{name: "PostgreSQL", load: videos.GetViewState},
		{name: "RedisWarm", load: cache.get},
	}
	for _, tc := range lookupCases {
		b.Run(tc.name, func(b *testing.B) {
			b.ReportAllocs()
			b.RunParallel(func(pb *testing.PB) {
				index := 0
				for pb.Next() {
					if _, err := tc.load(ctx, ids[index%len(ids)]); err != nil {
						b.Error(err)
						return
					}
					index++
				}
			})
		})
	}
}
