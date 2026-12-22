# Ytype — design notes

Ytype's chrome follows a Raycast-derived system: a quiet, near-black canvas where the screenshot is the only bright thing, with hairline borders instead of shadows-as-chrome and one white primary action.

## Tokens

| Role | Value |
|---|---|
| Canvas | `#07080a` |
| Surface | `#0d0d0d` |
| Surface elevated | `#101111` |
| Surface card (selected) | `#121212` |
| Hairline | `#242728` |
| Hairline strong | `rgba(255,255,255,0.16)` |
| Ink / body / mute | `#f4f4f6` / `#cdcdcd` / `#9c9c9d` |
| Selection accent | `#57c1ff` |

Annotation palette: red `#ff6161`, yellow `#ffc533`, green `#59d499`, blue `#57c1ff`, white, ink `#18191a`.

## Rules

- Dark only. The onboarding window and the dictation pill always use the dark appearance.
- One white primary action per view (**Start dictating**). Everything else is monochrome with a hairline.
- Depth comes from the surface ladder, gradient hairlines and soft accent glows, never from heavy shadows.
- Type is the system font (SF Pro), 12–14 px in chrome, medium to semibold.
- Colour is reserved for state: blue-to-violet for the live voice, green for done.

## The pill

A 104 × 34 smoked-glass capsule at the bottom centre of the screen while you speak. Thirteen bars scroll the last second of microphone level, newest on the right. Bars drift from white to the blue accent left to right. The edge is a gradient hairline, bright top-left to blue bottom-right. While transcribing, the bars become a slow travelling wave.

## The icon

A dark squircle with a cool glow rising from the bottom edge and seven uneven waveform bars, white to blue with one violet centre bar. A voice is never symmetric.
