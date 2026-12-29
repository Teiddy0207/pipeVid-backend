package v1

import (
	"net/http"

	"github.com/gofiber/fiber/v2"
	"github.com/google/uuid"
)

// validIDs answers 404 when an ID in the path is not a UUID in canonical form:
// no such row can exist, and PostgreSQL would reject the value with an error.
// Other spellings of the same UUID (upper case, no dashes) are refused too,
// because Redis keys such as view counters are built from the ID as given.
func validIDs(ctx *fiber.Ctx) error {
	for _, name := range []string{"id", "sessionID"} {
		v := ctx.Params(name)
		if v == "" {
			continue
		}
		if id, err := uuid.Parse(v); err != nil || id.String() != v {
			return errorResponse(ctx, http.StatusNotFound, "not found")
		}
	}
	return ctx.Next()
}
