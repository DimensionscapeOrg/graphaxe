# Canvas Fills

A parity check for the canvas fill and path work: gradients, per-corner rounded rectangles, and flat
alpha.

It exists because a Windows build draws through NanoVG, the other native targets through Cairo and HTML5
through the browser's canvas, so one of them can drift without anyone noticing. Rendering the same scene
through them and comparing is the only way a claim that they agree can be checked rather than assumed.

```bash
graphaxe build windows
```

```bash
graphaxe build windows -Dgx_canvas_cairo
```

```bash
graphaxe build html5
```

## What each row is for

**Linear.** The six-pair 135 degree ramp, drawn at the size it is displayed. The seventh swatch
ramps alpha rather than colour, from opaque to clear, which is the case that catches a backend
mishandling premultiplication.

**Solid alpha.** Four flat swatches at 1.0, 0.75, 0.5 and 0.25. These predate gradients entirely,
so if they are wrong the fault is in how the surface reaches the texture and not in the ramp. That
distinction is worth keeping: it is exactly the confusion that hid a premultiplied-alpha bug in the
Cairo path, where a quarter-alpha fill arrived opaque.

**Radial.** A ramp from the centre, a ramp with a non-zero inner radius so the core stays flat, and
a radial gradient under a rectangle to show the gradient is a fill and not a shape.

**Per-corner radii.** The two chat bubble forms, a box whose radii are far larger than it is (which
must scale down together into a stadium rather than fold inside out), a box with a single rounded
corner to pin the corner order, and a gradient inside a per-corner rectangle to prove the two
features compose.

**Stroked.** A per-corner rectangle with a stroke, to show the path closes cleanly.

## Reading it

The shapes should be indistinguishable between backends. The alpha ramp is the one to check first
and with a colour picker rather than an eye, since a backend that ignores alpha still produces a
picture that looks plausible on its own and only reveals itself next to a correct one.
