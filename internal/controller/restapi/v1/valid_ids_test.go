package v1

import (
	"net/http/httptest"
	"testing"

	"github.com/gofiber/fiber/v2"
	"github.com/stretchr/testify/require"
)

func TestValidIDs(t *testing.T) {
	app := fiber.New()
	app.Get("/videos/:id", validIDs, func(c *fiber.Ctx) error { return c.SendStatus(200) })
	for id, want := range map[string]int{
		"0b32bc72-3e49-4ecb-85f5-2f5cc82e876a": 200,
		"0B32BC72-3E49-4ECB-85F5-2F5CC82E876A": 404,
		"0b32bc723e494ecb85f52f5cc82e876a":     404,
		"edu-demo-1":                           404,
	} {
		res, err := app.Test(httptest.NewRequest("GET", "/videos/"+id, nil))
		require.NoError(t, err)
		require.Equal(t, want, res.StatusCode, id)
	}
}
