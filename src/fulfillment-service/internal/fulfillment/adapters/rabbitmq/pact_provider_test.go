package rabbitmq

import (
	"testing"

	"github.com/pact-foundation/pact-go/v2/message"
	"github.com/pact-foundation/pact-go/v2/models"
	"github.com/pact-foundation/pact-go/v2/provider"
)

func TestPactProviderFulfillmentMessages(t *testing.T) {
	verifier := provider.NewVerifier()
	err := verifier.VerifyProvider(t, provider.VerifyRequest{
		Provider:  "fulfillment-service",
		PactFiles: []string{pactDirectory(t) + "/order-service-fulfillment-service.json"},
		MessageHandlers: message.Handlers{
			"order.fulfillment.completed.v1": contractMessageHandler("READY"),
			"order.fulfillment.failed.v1":    contractMessageHandler("FAILED"),
		},
	})
	if err != nil {
		t.Fatal(err)
	}
}

func contractMessageHandler(status string) message.Handler {
	return func([]models.ProviderState) (message.Body, message.Metadata, error) {
		return contractFulfillment(status), message.Metadata{"contentType": "application/json"}, nil
	}
}
