package main

import (
	"os"
	"testing"
)

func TestReceipt(t *testing.T) {
	t.Chdir("../../..")
	p := Plan{ID: "same", Steps: []string{"test", "prove"}}
	test := Step{Name: "test", Outcome: "passed"}
	proof := Step{Name: "prove", Outcome: "passed"}
	failed := Step{Name: "test", Code: 2, Outcome: "failed"}
	for _, x := range []struct {
		name  string
		r     Result
		valid bool
	}{
		{"success", Result{"same", []Step{test, proof}, "passed"}, true},
		{"early failure", Result{"same", []Step{failed}, "failed"}, true},
		{"missing", Result{"same", nil, "passed"}, false},
		{"truncated", Result{"same", []Step{test}, "passed"}, false},
		{"wrong ID", Result{"other", []Step{test, proof}, "passed"}, false},
		{"reordered", Result{"same", []Step{proof, test}, "passed"}, false},
		{"continued", Result{"same", []Step{failed, proof}, "passed"}, false},
		{"duplicate", Result{"same", []Step{test, test}, "passed"}, false},
		{"wrong verdict", Result{"same", []Step{failed}, "passed"}, false},
		{"wrong exit", Result{"same", []Step{{Name: "test", Code: 2, Outcome: "passed"}, proof}, "passed"}, false},
	} {
		if err := validateResult(p, x.r); (err == nil) != x.valid {
			t.Errorf("%s: %v", x.name, err)
		}
	}
}

func TestPath(t *testing.T) {
	root := t.TempDir()
	for _, path := range []string{root + "/dbos", root + "/file"} {
		if err := os.Symlink(root, path); err != nil {
			t.Fatal(err)
		}
		if checkPath(path, false) == nil || checkPath(path, true) == nil {
			t.Error("followed link")
		}
	}
}
