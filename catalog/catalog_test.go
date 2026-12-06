package catalog

import (
	"net/url"
	"regexp"
	"strings"
	"testing"
)

func TestProvidersAreValid(t *testing.T) {
	providers := Providers()
	if len(providers) < 40 {
		t.Fatalf("got %d providers, want at least 40", len(providers))
	}
	placeholder := regexp.MustCompile(`[A-Z]{4,}`)
	groups := map[Group]int{}
	for _, p := range providers {
		groups[p.Group]++
		if p.IsCLI() != (p.Group == GroupSubscription) {
			t.Errorf("%s: only CLI providers are subscriptions", p.ID)
		}
		if p.IsCLI() && p.Executable == "" {
			t.Errorf("%s: a CLI provider must name its executable", p.ID)
		}
		if p.Kind != KindOpenAICompatible || p.ID == "custom" {
			continue
		}
		u, err := url.Parse(p.BaseURL)
		if err != nil {
			t.Errorf("%s: base URL: %v", p.ID, err)
			continue
		}
		wantScheme := "https"
		if p.Group == GroupLocal {
			wantScheme = "http"
		}
		if u.Scheme != wantScheme {
			t.Errorf("%s: scheme %q, want %q", p.ID, u.Scheme, wantScheme)
		}
		if p.Group == GroupLocal && p.NeedsKey {
			t.Errorf("%s: a local provider must not need a key", p.ID)
		}
		if p.Group != GroupLocal && !p.ShowsKeyField() {
			t.Errorf("%s: a cloud provider must show the key field", p.ID)
		}
		if placeholder.MatchString(p.BaseURL) && !p.AllowsBaseURLEdit() {
			t.Errorf("%s: a base URL with a placeholder must be editable", p.ID)
		}
	}
	for _, g := range []Group{GroupFree, GroupPaid, GroupLocal, GroupSubscription} {
		if groups[g] == 0 {
			t.Errorf("group %s has no providers", g)
		}
	}
}

func TestProviderFlags(t *testing.T) {
	anthropic, ok := ProviderByID("anthropic")
	if !ok || anthropic.KeyHeader != "x-api-key" {
		t.Fatalf("anthropic: %+v", anthropic)
	}
	mistral, _ := ProviderByID("mistral")
	if mistral.SupportsStreamUsage() {
		t.Error("mistral must not ask for stream usage")
	}
	openai, _ := ProviderByID("openai")
	if !openai.SupportsStreamUsage() {
		t.Error("openai must ask for stream usage")
	}
	if _, ok := ProviderByID("nope"); ok {
		t.Error("unknown ID must not match")
	}
}

func TestParseProvidersRejectsBadFiles(t *testing.T) {
	bad := []string{
		`{"version":1,"providers":[{"id":"x","name":"X","kind":"telepathy","group":"free"}]}`,
		`{"version":1,"providers":[{"id":"x","name":"X","kind":"openai-compatible","group":"vip"}]}`,
		`{"version":1,"providers":[{"id":"x","name":"X","kind":"openai-compatible","group":"free"},{"id":"x","name":"Y","kind":"openai-compatible","group":"free"}]}`,
		`not json`,
	}
	for _, doc := range bad {
		if _, err := ParseProviders([]byte(doc)); err == nil {
			t.Errorf("no error for %s", doc)
		}
	}
}

func TestPromptsBuildLikeTheMacApp(t *testing.T) {
	p := LoadPrompts()
	fix, err := p.Build("fix", "", "secret draft")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(fix.System, p.Rules+"\n\nTask: Correct the grammar") {
		t.Errorf("fix system prompt: %q", fix.System)
	}
	if fix.User != "<text>\nsecret draft\n</text>" || fix.Temperature != 0.2 {
		t.Errorf("fix user or temperature: %q %v", fix.User, fix.Temperature)
	}
	tone, err := p.Build("tone", "formal", "x")
	if err != nil || !strings.HasSuffix(tone.System, "Change the text to a formal tone for work. Correct all errors. Keep the original language.") {
		t.Errorf("tone: %v %q", err, tone.System)
	}
	tr, _ := p.Build("translate", "French", "x")
	if !strings.Contains(tr.System, "Translate the text into French.") || strings.Contains(tr.System, "{language}") {
		t.Errorf("translate: %q", tr.System)
	}
	if _, err := p.Build("tone", "angry", "x"); err == nil {
		t.Error("unknown tone must give an error")
	}
	if _, err := p.Build("dance", "", "x"); err == nil {
		t.Error("unknown action must give an error")
	}
	if len(p.Languages) == 0 || p.Languages[0] != "English" {
		t.Errorf("languages: %v", p.Languages)
	}
}
