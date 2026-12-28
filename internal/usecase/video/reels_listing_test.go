package video_test

import (
	"context"
	"slices"
	"testing"
	"time"

	"github.com/alicebob/miniredis/v2"
	"github.com/evrone/go-clean-template/internal/controller/restapi/v1/response"
	"github.com/evrone/go-clean-template/internal/entity"
	"github.com/evrone/go-clean-template/internal/repo"
	"github.com/evrone/go-clean-template/internal/repo/persistent/view"
	"github.com/evrone/go-clean-template/internal/usecase/video"
	redispkg "github.com/evrone/go-clean-template/pkg/redis"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// listingRepo serves List/GetByIDs from a newest-first slice, applying the
// same filters as the SQL repo.
type listingRepo struct {
	MockVideoRepo
	videos []entity.Video
}

func (r *listingRepo) GetByIDs(_ context.Context, ids []string) ([]entity.Video, error) {
	var out []entity.Video
	for _, v := range r.videos {
		if slices.Contains(ids, v.ID) {
			out = append(out, v)
		}
	}
	return out, nil
}

func (r *listingRepo) List(_ context.Context, f repo.VideoFilter) ([]entity.Video, int, error) {
	var out []entity.Video
	for _, v := range r.videos {
		if (f.IsReel != nil && v.IsReel != *f.IsReel) ||
			(f.UserID != "" && v.UserID != f.UserID) ||
			slices.Contains(f.ExcludeIDs, v.ID) {
			continue
		}
		out = append(out, v)
	}
	total := len(out)
	start := min(int(f.Offset), total)
	return out[start:min(start+int(f.Limit), total)], total, nil
}

// newListingUC ranks the given IDs highest first in today's trending bucket.
func newListingUC(t *testing.T, ranked ...string) *video.UseCase {
	t.Helper()
	mr := miniredis.RunT(t)
	rdb, err := redispkg.New(mr.Addr(), "", 0)
	require.NoError(t, err)
	t.Cleanup(func() { _ = rdb.Close() })
	for i, id := range ranked {
		_, err := mr.ZAdd("trending:views:"+time.Now().UTC().Format("2006-01-02"), float64(len(ranked)-i), id)
		require.NoError(t, err)
	}

	videos := []entity.Video{
		{ID: "reel-new", UserID: "owner", IsReel: true},
		{ID: "vod-1", UserID: "owner"},
		{ID: "reel-b", UserID: "owner", IsReel: true},
		{ID: "reel-a", UserID: "other", IsReel: true},
		{ID: "vod-2", UserID: "other"},
	}
	return video.New(&listingRepo{videos: videos}, view.New(nil, rdb), nil, nil, nil, nil)
}

func pageIDs(p response.PageResponse[response.VideoResponse]) []string {
	ids := []string{}
	for _, v := range p.Data {
		ids = append(ids, v.ID)
	}
	return ids
}

func TestGetReelsFeed_IncludesUnwatchedReels(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name   string
		ranked []string
		page   int
		limit  int
		want   []string
	}{
		{"unwatched reel follows ranked ones", []string{"vod-1", "reel-a", "reel-b"}, 1, 10, []string{"reel-a", "reel-b", "reel-new"}},
		{"page straddles ranked and unwatched", []string{"reel-a"}, 1, 2, []string{"reel-a", "reel-new"}},
		{"next page continues without repeats", []string{"reel-a"}, 2, 2, []string{"reel-b"}},
		{"full ranked page still reports the total", []string{"reel-a", "reel-b"}, 1, 2, []string{"reel-a", "reel-b"}},
		{"no ranking is newest first", nil, 1, 10, []string{"reel-new", "reel-b", "reel-a"}},
		{"invalid page falls back to the first", []string{"reel-a"}, 0, 2, []string{"reel-a", "reel-new"}},
		{"past the end is empty", []string{"reel-a"}, 5, 2, []string{}},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()

			res, err := newListingUC(t, tc.ranked...).GetReelsFeed(context.Background(), "", "7d", tc.page, tc.limit)
			require.NoError(t, err)
			assert.Equal(t, tc.want, pageIDs(res))
			assert.Equal(t, 3, res.Pagination.TotalItems)
		})
	}
}

func TestListPublicVideos_Reels(t *testing.T) {
	t.Parallel()
	ctx := context.Background()

	home, err := newListingUC(t).ListPublicVideos(ctx, "", "", "", 1, 10)
	require.NoError(t, err)
	assert.Equal(t, []string{"vod-1", "vod-2"}, pageIDs(home))
	assert.Equal(t, 2, home.Pagination.TotalItems)

	channel, err := newListingUC(t).ListPublicVideos(ctx, "owner", "", "", 1, 10)
	require.NoError(t, err)
	assert.Equal(t, []string{"reel-new", "vod-1", "reel-b"}, pageIDs(channel))

	search, err := newListingUC(t).ListPublicVideos(ctx, "", "", "anything", 1, 10)
	require.NoError(t, err)
	assert.Contains(t, pageIDs(search), "reel-new")
}

func TestGetTrending_ExcludesReels(t *testing.T) {
	t.Parallel()
	ctx := context.Background()

	res, err := newListingUC(t, "reel-a", "vod-2", "vod-1").GetTrending(ctx, "24h", "owner", 1, 10)
	require.NoError(t, err)
	assert.Equal(t, []string{"vod-2", "vod-1"}, pageIDs(res))

	// The no-ranking fallback hides reels too.
	res, err = newListingUC(t).GetTrending(ctx, "24h", "owner", 1, 10)
	require.NoError(t, err)
	assert.Equal(t, []string{"vod-1"}, pageIDs(res))
}
