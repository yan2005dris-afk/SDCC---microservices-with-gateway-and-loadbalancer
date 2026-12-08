package platform

import (
	"net/url"
	"testing"
)

func TestLoadConfigRequiresCredentials(t *testing.T) {
	t.Setenv("DATABASE_URL", "")
	t.Setenv("DB_PASSWORD", "")
	t.Setenv("RABBITMQ_URL", "amqp://guest:guest@localhost:5672/")
	if _, err := LoadConfig(); err == nil {
		t.Fatal("LoadConfig() error = nil, want missing database credentials error")
	}

	t.Setenv("DB_PASSWORD", "postgres-secret")
	t.Setenv("RABBITMQ_URL", "")
	t.Setenv("RABBITMQ_PASSWORD", "")
	if _, err := LoadConfig(); err == nil {
		t.Fatal("LoadConfig() error = nil, want missing RabbitMQ credentials error")
	}
}

func TestLoadConfigRequiresTLSByDefault(t *testing.T) {
	t.Setenv("DATABASE_URL", "")
	t.Setenv("DB_PASSWORD", "postgres-secret")
	t.Setenv("DB_SSLMODE", "")
	t.Setenv("RABBITMQ_URL", "")
	t.Setenv("RABBITMQ_PASSWORD", "rabbit-secret")
	config, err := LoadConfig()
	if err != nil {
		t.Fatal(err)
	}
	databaseURL, err := url.Parse(config.DatabaseURL)
	if err != nil {
		t.Fatal(err)
	}
	if got := databaseURL.Query().Get("sslmode"); got != "require" {
		t.Fatalf("sslmode = %q, want require", got)
	}
}
