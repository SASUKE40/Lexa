// Package catalog reads the provider list and the prompts that the Mac app and the
// Windows and Linux app share. The JSON files in this folder are the only copy:
// Lexa/Catalog has symbolic links to them, and Go embeds them.
package catalog

import (
	_ "embed"
	"encoding/json"
	"fmt"
	"strings"
)

//go:embed providers.json
var providersJSON []byte

//go:embed prompts.json
var promptsJSON []byte

// Kind tells how Lexa talks to a provider.
type Kind string

const (
	KindOpenAICompatible Kind = "openai-compatible"
	KindCodexCLI         Kind = "codex-cli"
	KindClaudeCLI        Kind = "claude-cli"
	KindGeminiCLI        Kind = "gemini-cli"
	KindAppleOnDevice    Kind = "apple-on-device"
)

// Group is the section of the provider menu.
type Group string

const (
	GroupFree         Group = "free"
	GroupPaid         Group = "paid"
	GroupLocal        Group = "local"
	GroupSubscription Group = "subscription"
)

// Title is the text of the menu section.
func (g Group) Title() string {
	switch g {
	case GroupFree:
		return "Free API Providers"
	case GroupPaid:
		return "Paid API Providers"
	case GroupLocal:
		return "Local"
	case GroupSubscription:
		return "Subscriptions"
	}
	return string(g)
}

// Provider is one entry of providers.json.
type Provider struct {
	ID              string            `json:"id"`
	Name            string            `json:"name"`
	Kind            Kind              `json:"kind"`
	Group           Group             `json:"group"`
	BaseURL         string            `json:"baseURL,omitempty"`
	DefaultModel    string            `json:"defaultModel,omitempty"`
	SuggestedModels []string          `json:"suggestedModels,omitempty"`
	KeyURL          string            `json:"keyURL,omitempty"`
	NeedsKey        bool              `json:"needsKey,omitempty"`
	KeyIsOptional   bool              `json:"keyIsOptional,omitempty"`
	Note            string            `json:"note,omitempty"`
	ExtraHeaders    map[string]string `json:"extraHeaders,omitempty"`
	KeyHeader       string            `json:"keyHeader,omitempty"`
	EditableBaseURL bool              `json:"editableBaseURL,omitempty"`
	// AcceptsStreamUsage is nil when the file leaves it out, which means true.
	AcceptsStreamUsage *bool    `json:"acceptsStreamUsage,omitempty"`
	Executable         string   `json:"executable,omitempty"`
	SignIn             []string `json:"signIn,omitempty"`
}

// IsCLI is true for providers that start the CLI of the user.
func (p Provider) IsCLI() bool {
	return p.Kind == KindCodexCLI || p.Kind == KindClaudeCLI || p.Kind == KindGeminiCLI
}

// AllowsBaseURLEdit is true when the user can change the base URL.
func (p Provider) AllowsBaseURLEdit() bool {
	return p.Kind == KindOpenAICompatible && (p.Group == GroupLocal || p.EditableBaseURL)
}

// ShowsKeyField is true when Settings shows the API key field.
func (p Provider) ShowsKeyField() bool { return p.NeedsKey || p.KeyIsOptional }

// SupportsStreamUsage is true when the request can ask for token usage in the stream.
func (p Provider) SupportsStreamUsage() bool {
	return p.Kind == KindOpenAICompatible && (p.AcceptsStreamUsage == nil || *p.AcceptsStreamUsage)
}

type providerFile struct {
	Version   int        `json:"version"`
	Providers []Provider `json:"providers"`
}

var validKinds = map[Kind]bool{
	KindOpenAICompatible: true, KindCodexCLI: true, KindClaudeCLI: true, KindGeminiCLI: true, KindAppleOnDevice: true,
}

var validGroups = map[Group]bool{GroupFree: true, GroupPaid: true, GroupLocal: true, GroupSubscription: true}

// ParseProviders decodes a providers.json document and rejects unknown kinds, groups, and duplicate IDs.
func ParseProviders(data []byte) ([]Provider, error) {
	var file providerFile
	if err := json.Unmarshal(data, &file); err != nil {
		return nil, err
	}
	seen := map[string]bool{}
	for _, p := range file.Providers {
		if p.ID == "" || p.Name == "" {
			return nil, fmt.Errorf("a provider has no id or name")
		}
		if seen[p.ID] {
			return nil, fmt.Errorf("provider %q occurs two times", p.ID)
		}
		seen[p.ID] = true
		if !validKinds[p.Kind] {
			return nil, fmt.Errorf("provider %q has the unknown kind %q", p.ID, p.Kind)
		}
		if !validGroups[p.Group] {
			return nil, fmt.Errorf("provider %q has the unknown group %q", p.ID, p.Group)
		}
	}
	return file.Providers, nil
}

// Providers returns the embedded provider list in menu order.
func Providers() []Provider {
	providers, err := ParseProviders(providersJSON)
	if err != nil {
		panic("catalog: providers.json is not valid: " + err.Error())
	}
	return providers
}

// ProviderByID returns the provider with the ID, or false.
func ProviderByID(id string) (Provider, bool) {
	for _, p := range Providers() {
		if p.ID == id {
			return p, true
		}
	}
	return Provider{}, false
}

// Action is one writing action of prompts.json.
type Action struct {
	Temperature float64 `json:"temperature"`
	Instruction string  `json:"instruction"`
}

// Tone is one tone of prompts.json.
type Tone struct {
	ID          string `json:"id"`
	Title       string `json:"title"`
	Instruction string `json:"instruction"`
}

// Prompts is the content of prompts.json.
type Prompts struct {
	Version      int               `json:"version"`
	Rules        string            `json:"rules"`
	TaskPrefix   string            `json:"taskPrefix"`
	TextTemplate string            `json:"textTemplate"`
	Actions      map[string]Action `json:"actions"`
	Tones        []Tone            `json:"tones"`
	Languages    []string          `json:"languages"`
}

// LoadPrompts returns the embedded prompts.
func LoadPrompts() Prompts {
	var prompts Prompts
	if err := json.Unmarshal(promptsJSON, &prompts); err != nil {
		panic("catalog: prompts.json is not valid: " + err.Error())
	}
	return prompts
}

// Request is the system prompt, the user message, and the temperature for one action.
type Request struct {
	System      string
	User        string
	Temperature float64
}

// Build makes the request for an action: "fix", "improve", "tone" (with a tone ID),
// or "translate" (with a language). It gives the same text as PromptBuilder in the Mac app.
func (p Prompts) Build(action, argument, text string) (Request, error) {
	a, ok := p.Actions[action]
	if !ok {
		return Request{}, fmt.Errorf("unknown action %q", action)
	}
	instruction := a.Instruction
	switch action {
	case "tone":
		var tone *Tone
		for i := range p.Tones {
			if p.Tones[i].ID == argument {
				tone = &p.Tones[i]
			}
		}
		if tone == nil {
			return Request{}, fmt.Errorf("unknown tone %q", argument)
		}
		instruction = strings.ReplaceAll(instruction, "{tone}", tone.Instruction)
	case "translate":
		instruction = strings.ReplaceAll(instruction, "{language}", argument)
	}
	return Request{
		System:      p.Rules + p.TaskPrefix + instruction,
		User:        strings.ReplaceAll(p.TextTemplate, "{text}", text),
		Temperature: a.Temperature,
	}, nil
}
