# Weave website visuals

Animated HTML product visuals for the marketing site, built from the real Weave UI:
the tokens, sidebar, tabs, buttons, pills and tables come from
`lwc/weaveTemplateBuilder/weaveTemplateBuilder.css` and `branding/ui-system/`.

Open `index.html` to see them all.

| File | Website section | What plays |
|---|---|---|
| `hero-composer.html` | Hero | Composer on an Opportunity: merge tags resolve, recipients + PDF attach, Send, activity logged |
| `templates.html` | Templates | Field finder → merge tag → related table → Preview with real data |
| `branding.html` | Branding | Switching brand kits recolors email, PDF and signing page |
| `sending.html` | Sending & automation | Scheduler runs a bulk send, field stamp + task, Flow-triggered send |
| `esignature.html` | E-signature | 3 signers in order, PIN, signature drawn, write-back, signed PDF to Files |
| `pdfs.html` | Documents & PDFs | Named packet: 3 templates merged into one PDF, saved to Files, public link |
| `admin.html` | Admin & control | Draft → Active, Send History, then the Sender (send-only) view |

## Using them on the site

Each page needs `weave-visuals.css` and `weave-visuals.js` next to it. Easiest is an iframe:

```html
<iframe src="/visuals/templates.html" title="Weave template builder" loading="lazy"
        style="width:100%;border:0;aspect-ratio:16/11"></iframe>
```

- Each visual is drawn at a fixed design size (960px wide) and scales down to fit its container, so it works at phone width.
- Animations loop only while on screen.
- `prefers-reduced-motion` shows the final frame with no motion. Add `?static` to any URL to force that, e.g. to grab a poster PNG.
- All CSS is scoped under `.wv`, so the markup can also be pasted inline into a page without clashing.
- Fonts are Newsreader + Plus Jakarta Sans from Google Fonts, the same as the website.

All names and data (Brightwater Logistics, Sarah Mitchell…) are fictional and match the existing website copy.
