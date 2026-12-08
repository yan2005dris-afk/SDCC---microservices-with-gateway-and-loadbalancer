package domain

import (
	"errors"
	"strings"
	"testing"
)

func TestPrepareInputNormalizeAndValidate(t *testing.T) {
	input := PrepareInput{
		OrderNumber:   " ORD-1 ",
		CorrelationID: " cid-1 ",
		Items:         []Item{{ProductCode: "SKU-1", Quantity: 1}},
	}
	if err := input.NormalizeAndValidate(); err != nil {
		t.Fatal(err)
	}
	if input.OrderNumber != "ORD-1" || input.CorrelationID != "cid-1" {
		t.Fatalf("normalized input = %+v, want trimmed order and correlation IDs", input)
	}
}

func TestPrepareInputRejectsInvalidValues(t *testing.T) {
	for _, testCase := range []struct {
		name  string
		input PrepareInput
	}{
		{name: "missing order number", input: PrepareInput{Items: []Item{{ProductCode: "SKU-1", Quantity: 1}}}},
		{name: "missing items", input: PrepareInput{OrderNumber: "ORD-1"}},
		{name: "missing product code", input: PrepareInput{OrderNumber: "ORD-1", Items: []Item{{Quantity: 1}}}},
		{name: "non-positive quantity", input: PrepareInput{OrderNumber: "ORD-1", Items: []Item{{ProductCode: "SKU-1"}}}},
	} {
		t.Run(testCase.name, func(t *testing.T) {
			if err := testCase.input.NormalizeAndValidate(); !errors.Is(err, ErrInvalidInput) {
				t.Fatalf("NormalizeAndValidate() error = %v, want ErrInvalidInput", err)
			}
		})
	}
}

func TestPrepareInputRejectsUnboundedValues(t *testing.T) {
	validItem := Item{ProductCode: "SKU-1", Quantity: 1}
	tooManyItems := make([]Item, 101)
	for index := range tooManyItems {
		tooManyItems[index] = validItem
	}
	for _, testCase := range []struct {
		name  string
		input PrepareInput
	}{
		{name: "too many items", input: PrepareInput{OrderNumber: "ORD-1", Items: tooManyItems}},
		{name: "oversized order number", input: PrepareInput{OrderNumber: strings.Repeat("O", 65), Items: []Item{validItem}}},
		{name: "oversized product code", input: PrepareInput{OrderNumber: "ORD-1", Items: []Item{{ProductCode: strings.Repeat("S", 51), Quantity: 1}}}},
		{name: "oversized product name", input: PrepareInput{OrderNumber: "ORD-1", Items: []Item{{ProductCode: "SKU-1", ProductName: strings.Repeat("N", 151), Quantity: 1}}}},
		{name: "excessive quantity", input: PrepareInput{OrderNumber: "ORD-1", Items: []Item{{ProductCode: "SKU-1", Quantity: 1_000_001}}}},
	} {
		t.Run(testCase.name, func(t *testing.T) {
			if err := testCase.input.NormalizeAndValidate(); !errors.Is(err, ErrInvalidInput) {
				t.Fatalf("NormalizeAndValidate() error = %v, want ErrInvalidInput", err)
			}
		})
	}
}
