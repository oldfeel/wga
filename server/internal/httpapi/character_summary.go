package httpapi

import (
	"encoding/json"
	"fmt"
	"sort"
	"strings"
)

type talentTabLite struct {
	Name         string `json:"name"`
	PointsSpent  int    `json:"points_spent"`
	OrderIndex   *int   `json:"order_index"`
}

type talentGroupLite struct {
	Index  *int            `json:"index"`
	Active bool            `json:"active"`
	Name   string          `json:"name"`
	Tabs   []talentTabLite `json:"tabs"`
}

type talentsLite struct {
	Groups []talentGroupLite `json:"groups"`
}

type professionLite struct {
	Name         string `json:"name"`
	SkillCurrent *int   `json:"skill_current"`
	SkillMax     *int   `json:"skill_max"`
}

// summarizeTalentFromPayload builds "神圣 32/11/8" from classic 3-tree tabs.
func summarizeTalentFromPayload(payload []byte) (spec string, points string, label string) {
	if len(payload) == 0 {
		return "", "", ""
	}
	var root struct {
		Talents *talentsLite `json:"talents"`
	}
	if json.Unmarshal(payload, &root) != nil || root.Talents == nil || len(root.Talents.Groups) == 0 {
		return "", "", ""
	}
	groups := root.Talents.Groups
	var g *talentGroupLite
	for i := range groups {
		if groups[i].Active && len(groups[i].Tabs) > 0 {
			g = &groups[i]
			break
		}
	}
	if g == nil {
		for i := range groups {
			if len(groups[i].Tabs) > 0 {
				g = &groups[i]
				break
			}
		}
	}
	if g == nil {
		return "", "", ""
	}
	tabs := append([]talentTabLite(nil), g.Tabs...)
	sort.SliceStable(tabs, func(i, j int) bool {
		oi, oj := 999, 999
		if tabs[i].OrderIndex != nil {
			oi = *tabs[i].OrderIndex
		}
		if tabs[j].OrderIndex != nil {
			oj = *tabs[j].OrderIndex
		}
		if oi != oj {
			return oi < oj
		}
		return i < j
	})
	if len(tabs) == 0 {
		return "", "", ""
	}
	parts := make([]string, 0, len(tabs))
	bestIdx := 0
	bestPts := -1
	for i, t := range tabs {
		parts = append(parts, fmt.Sprintf("%d", t.PointsSpent))
		if t.PointsSpent > bestPts {
			bestPts = t.PointsSpent
			bestIdx = i
		}
	}
	spec = strings.TrimSpace(tabs[bestIdx].Name)
	points = strings.Join(parts, "/")
	if spec != "" {
		label = spec + " " + points
	} else {
		label = points
	}
	return spec, points, label
}

func professionsFromPayload(payload []byte) []map[string]any {
	if len(payload) == 0 {
		return nil
	}
	var root struct {
		Professions []professionLite `json:"professions"`
	}
	if json.Unmarshal(payload, &root) != nil || len(root.Professions) == 0 {
		return nil
	}
	out := make([]map[string]any, 0, len(root.Professions))
	for _, p := range root.Professions {
		name := strings.TrimSpace(p.Name)
		if name == "" {
			continue
		}
		item := map[string]any{"name": name}
		if p.SkillCurrent != nil {
			item["skill_current"] = *p.SkillCurrent
		}
		if p.SkillMax != nil {
			item["skill_max"] = *p.SkillMax
		}
		out = append(out, item)
	}
	if len(out) == 0 {
		return nil
	}
	return out
}
