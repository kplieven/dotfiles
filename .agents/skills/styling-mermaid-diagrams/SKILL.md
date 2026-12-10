---
name: styling-mermaid-diagrams
description: Use when creating or styling Mermaid diagrams for this user, especially when they want a polished diagram or a rendered image.
---

# Styling Mermaid diagrams

## Preferred style

- Keep diagrams simple and layouts easy to follow, with few unnecessary bends or crossings.
- Use a dark Tokyo Night-inspired background (`#1a1b26`), clean flat boxes without shadows, and subtle rounded corners.
- Use bold Ubuntu Sans text. Use subdued neutral gray (`#a8a8b2`) for lines and arrows, not bright blue.
- Use restrained color accents for meaning: blue for generated code, amber for provider-implemented code, and a slight neutral/lavender highlight for public API. Adapt these semantics to the diagram.

## Workflow

1. Write Mermaid source and make its content and grouping accurate. Prefer the simplest diagram that communicates the intended relationships.
2. Set the theme and layout in the source so it can be reproduced. For flowcharts, this configuration produced the approved style with Mermaid CLI 12.0.0:

   ```mermaid
   %%{init: {"theme":"base","look":"classic","flowchart":{"curve":"step","nodeSpacing":45,"rankSpacing":70},"themeCSS":".nodeLabel, .edgeLabel { font-weight: 700 !important; } .node rect, .cluster rect { rx: 6px; ry: 6px; }","themeVariables":{"darkMode":true,"background":"#1a1b26","primaryColor":"#24283b","primaryTextColor":"#c0caf5","primaryBorderColor":"#7aa2f7","lineColor":"#a8a8b2","secondaryColor":"#1f2335","tertiaryColor":"#292e42","clusterBkg":"#1f2335","clusterBorder":"#414868","titleColor":"#c0caf5","edgeLabelBackground":"#1a1b26","fontFamily":"Ubuntu Sans"}}}%%
   flowchart LR
     A["Example"] --> B["Example"]
   ```

3. Render a high-resolution PNG with the bundled `render-mermaid.sh` script and inspect it for legibility, clipping, correct colors, rounded corners, and edge routing. Run `~/.agents/skills/styling-mermaid-diagrams/render-mermaid.sh diagram.mmd` to write `diagram.png` beside the source, or provide a second argument to choose the output path. The script requires Mermaid CLI (`mmdc`) and keeps its temporary configuration out of the source directory.
4. The chat's inline Mermaid renderer can use different styling or routing. When it disagrees with a good local render, show the PNG rather than claiming the inline diagram matches.
5. If Chromium fails to start, diagnose its environment; `--no-sandbox` was needed on this machine previously, but use it only when appropriate and permitted.

The approved reference and source are at `~/notes/barcolabs-pub-sub/thermostat-overview.png` and `~/notes/barcolabs-pub-sub/thermostat-overview.md`.
