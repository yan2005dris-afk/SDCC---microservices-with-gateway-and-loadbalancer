package platform

import (
	"fmt"
	"net"
	"net/url"
	"os"
	"strings"
)

type Config struct {
	DatabaseURL string
	RabbitMQURL string
	GRPCAddress string
}

func LoadConfig() (Config, error) {
	databaseURL, err := postgresURL()
	if err != nil {
		return Config{}, err
	}
	rabbitMQURL, err := rabbitMQURL()
	if err != nil {
		return Config{}, err
	}
	return Config{DatabaseURL: databaseURL, RabbitMQURL: rabbitMQURL, GRPCAddress: envOr("GRPC_ADDRESS", ":9090")}, nil
}

func postgresURL() (string, error) {
	if value := envOr("DATABASE_URL", ""); value != "" {
		return value, nil
	}
	password := os.Getenv("DB_PASSWORD")
	if password == "" {
		return "", fmt.Errorf("DB_PASSWORD or DATABASE_URL must be configured")
	}
	host := envOr("DB_HOST", "postgres-primary")
	port := envOr("DB_PORT", "5432")
	user := envOr("DB_USER", "admin")
	database := envOr("DB_NAME", "fulfillment_db")
	query := url.Values{}
	query.Set("sslmode", envOr("DB_SSLMODE", "require"))
	return (&url.URL{
		Scheme:   "postgres",
		User:     url.UserPassword(user, password),
		Host:     net.JoinHostPort(host, port),
		Path:     "/" + database,
		RawQuery: query.Encode(),
	}).String(), nil
}

func rabbitMQURL() (string, error) {
	if value := envOr("RABBITMQ_URL", ""); value != "" {
		return value, nil
	}
	password := os.Getenv("RABBITMQ_PASSWORD")
	if password == "" {
		return "", fmt.Errorf("RABBITMQ_PASSWORD or RABBITMQ_URL must be configured")
	}
	vhost := envOr("RABBITMQ_VHOST", "/")
	path := "/"
	if strings.Trim(vhost, "/") != "" {
		path += strings.Trim(vhost, "/")
	}
	return (&url.URL{
		Scheme: "amqp",
		User:   url.UserPassword(envOr("RABBITMQ_USER", "sdcc_user"), password),
		Host:   net.JoinHostPort(envOr("RABBITMQ_HOST", "rabbitmq"), envOr("RABBITMQ_PORT", "5672")),
		Path:   path,
	}).String(), nil
}

func envOr(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}
