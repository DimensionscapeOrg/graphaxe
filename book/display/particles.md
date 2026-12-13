# Particles

`ParticleEmitter` is one of the most useful "small but powerful" pieces of Graphaxe.

It is not a toy emitter bolted onto the side of the renderer. It is a real display object with a
clear rendering path, fixed capacity, texture-variant support, and a straightforward update model.
Used well, it covers an enormous amount of production-facing work:

- smoke, sparks, embers, dust, snow, mist
- thrusters, trails, magic glows, burst hits
- UI accents and celebratory bursts
- ambient scene dressing that would be awkward as individual images

## What It Actually Is

`gx.particles.ParticleEmitter` extends `ParticleBatch`, which is a `MeshBatch`, and implements
`IAdvanceable`.

That combination explains most of its behavior:

- it lives in the display tree like any other display object
- you can position, scale, fade, clip, or mask it like other scene content
- it advances over time either manually or through `runtime.juggler`
- it is built to render many simple particles efficiently as one system

It also starts with some sensible defaults:

- `interactive = false`
- `blendMode = BlendMode.ADD`
- `drawMode = ParticleEmitterDrawMode.AUTO`

Those defaults match the most common use case: visual effects that should not steal input and often
look best with additive blending.

## Draw Mode

`drawMode` says how the particles are drawn:

- `ParticleEmitterDrawMode.AUTO`: as instances where the runtime and the textures allow it, as meshes
  otherwise
- `ParticleEmitterDrawMode.INSTANCED`: the same, for an emitter whose code should say that instances are meant
- `ParticleEmitterDrawMode.BATCHED`: always as meshes, which can share a draw with what is round them

Use `AUTO` by default.

Use `BATCHED` for lighter decorative effects, when you want the emitter to share draws with the scene
round it.

```haxe
sparks.drawMode = ParticleEmitterDrawMode.BATCHED;
```

That is a trade:

- `INSTANCED` is better for large particle counts
- `BATCHED` is better when cross-batching with nearby scene sprites matters more than raw particle throughput

## Start With One Emitter, One Texture

The simplest emitter is still a very capable one.

Assume `sparkTexture` has already been loaded:

```haxe
var sparks = new ParticleEmitter(sparkTexture, 256);
sparks.emissionRate = 30.0;
sparks.emitterX = 0.0;
sparks.emitterY = 0.0;
sparks.angle = -Math.PI * 0.5;
sparks.spread = Math.PI * 0.6;
sparks.gravityY = 0.0;
sparks.drag = 0.2;
sparks.speedMin = 60.0;
sparks.speedMax = 140.0;
sparks.scaleMin = 0.08;
sparks.scaleMax = 0.22;
sparks.lifeMin = 0.2;
sparks.lifeMax = 0.45;
sparks.spinMin = -4.0;
sparks.spinMax = 4.0;
sparks.alphaStart = 0.7;
sparks.emitColor = 0x7EEBFF;

sparks.x = 480.0;
sparks.y = 270.0;
addChild(sparks);

runtime.juggler.add(sparks);
sparks.start(0.2);
```

That is already enough for exhaust, a reactor vent, a rune flare, or a UI celebration depending on
the texture and blend mode.

## Capacity Is A Design Decision

The second constructor argument is `maxParticles`.

That is the maximum number of live particles the system can hold at once. When the system is full,
new emissions are simply capped by available space.

Treat that number as a budget, not a default to inflate forever.

A good rule of thumb:

- use smaller capacities for short bursts and UI accents
- use medium capacities for trails and localized ambient FX
- use larger capacities only when the effect truly fills space for long stretches

Many scenes are better with three focused emitters of `200` to `400` particles each than one giant
emitter with a four-digit budget just because it feels "safer."

## Continuous Emission Versus One-Shot Bursts

Graphaxe supports both patterns directly.

### Continuous Emitters

Use `start(...)` and `stop(...)` when the effect behaves like a live source:

- engine trail
- smoke stack
- weather strip
- orbiting sparks around a machine

`start(prewarmSeconds)` is especially useful. Prewarming makes the effect look established
immediately instead of ramping up from empty.

The showcase reactor and fleet demos both use this heavily for effects that should feel alive the
moment the scene activates.

### Bursts

Use `emitBurst(...)` when the effect is an event:

- click pulse
- hit spark
- button celebration
- explosion accent

```haxe
burstSystem.emitBurst(
	x,
	y,
	32,
	0xFFB55D,
	120.0,
	280.0,
	0.12,
	0.35,
	0.10,
	0.28,
	0.95
);
```

This is a very nice Graphaxe convenience because you do not have to spin up a separate one-frame
emitter object just to get a radial event effect.

## Local Emitter Space Is A Useful Trick

`ParticleEmitter` itself has normal display transforms like `x`, `y`, `scaleX`, `scaleY`, `alpha`,
and so on.

Inside that system, the emitter source lives at:

- `emitterX`
- `emitterY`
- `angle`
- `spread`
- `emissionAreaWidth`
- `emissionAreaHeight`

That split is useful:

- move the whole system by changing the display object's transform
- move the source within the system by changing `emitterX` and `emitterY`

The showcase scenes use the second pattern a lot. The particle system stays attached to one layer,
and the emitter position is animated locally every frame.

That tends to produce cleaner scene code than constantly reparenting emitters.

## The Most Important Tuning Knobs

These are the fields you will reach for constantly:

- `emissionRate`
- `lifeMin`, `lifeMax`
- `speedMin`, `speedMax`
- `scaleMin`, `scaleMax`, `scaleEnd`
- `rotationMin`, `rotationMax`
- `spinMin`, `spinMax`
- `alignToVelocity`
- `gravityX`, `gravityY`
- `drag`
- `angle`, `spread`
- `alphaStart`, `alphaEnd`, `fadeIn`
- `emitColor`, `endColor`
- `emissionShape`

Here is a practical way to think about them:

- life controls visual persistence
- speed controls how explosive or calm the motion feels
- spread controls whether the source feels tight or diffuse
- drag controls how "airy" or "heavy" the particles feel
- gravity gives direction and weight
- scale range does a surprising amount of work for richness

If an effect feels wrong, it is often not because you need a new renderer feature. It is usually one
of those values fighting the texture choice.

## Change Over A Particle's Life

A particle can fade in, change colour and shrink or grow as it ages, and start anywhere in a shape:

```haxe
var fire = new ParticleEmitter(sparkTexture, 240);
fire.emitColor = 0xFFD27A;
fire.colorOverLife = true;
fire.endColor = 0xB3261E;
fire.fadeIn = 0.1;      // the first tenth of its life
fire.fadeCurve = 1.0;   // even; 2, the default, drops quickly and lingers
fire.scaleEnd = 0.3;
fire.gravityY = -60.0;  // the default is 24, downwards
fire.emissionShape = ParticleEmissionShape.ELLIPSE; // or RECTANGLE, RING
fire.emissionAreaWidth = 40.0;
fire.emissionAreaHeight = 10.0;
fire.emissionRate = 90.0;
```

`alphaEnd` is what it fades to. `scaleVelocityMin` and `scaleVelocityMax` give each particle a size drift
of its own.

## Which Way Particles Face

A particle starts turned anywhere round, which suits smoke, dust and round sparks. Give it a range to start in, in
radians, when the art has an upright:

```haxe
leaves.rotationMin = -0.4;
leaves.rotationMax = 0.4;
```

Streaks should point the way they go. With `alignToVelocity`, particles face along their travel, turning as gravity
bends their path, and the rotation range and spin no longer apply:

```haxe
rain.alignToVelocity = true;
rain.textureAngle = Math.PI * 0.5; // the drop is drawn pointing down
```

`textureAngle` is the way the art is drawn pointing: 0 is right, `Math.PI * 0.5` is down. One that stops moving keeps
its angle.

## Blend Mode Changes The Personality Of The Effect

`ParticleEmitter` defaults to `BlendMode.ADD`, which is excellent for:

- sparks
- energy
- magic glows
- sci-fi accents

But smoke, dust, ash, and fog often look better with `BlendMode.NORMAL`.

That is an easy win many teams miss. If a smoke effect looks too neon, the first thing to try is
not a different lifetime curve. It is usually a different blend mode.

## Texture Variants Make Cheap Effects Look Richer

One texture can go far. A small set of variants goes much further.

`ParticleEmitter` supports:

- `addTextureVariant(...)`
- `setTextureVariants(...)`
- `clearTextureVariants()`
- `randomizeTextureVariants`

This is excellent for:

- mixing a spark shard with a round disc
- varying smoke silhouettes
- alternating leaf or snow shapes
- adding subtle shape diversity without another emitter

```haxe
var smoke = new ParticleEmitter(smokeA, 180);
smoke.addTextureVariant(smokeB);
smoke.addTextureVariant(smokeC);
smoke.randomizeTextureVariants = true;
```

This is often a better trade than stacking multiple emitters that all have nearly the same motion.

## Juggler Integration Is The Normal Path

Because `ParticleEmitter` implements `IAdvanceable`, the normal Graphaxe workflow is:

- add it to the display tree
- add it to `runtime.juggler`
- start or stop emission based on scene state

When a scene deactivates, do not forget the matching teardown:

```haxe
runtime.juggler.remove(smoke);
smoke.stop(true);
```

That mirrors the showcase demos and is the right habit to build early. It keeps inactive effects
from simulating offscreen just because they are still alive in memory.

## When To Use Particles Versus Other Tools

Use `ParticleEmitter` when:

- the effect is made of many short-lived similar sprites
- the source is procedural
- density matters more than per-particle individuality

Use `Animation` when:

- the effect is really one authored flipbook
- timing is important but particle behavior is not

Use ordinary `Image` or `Sprite` objects when:

- there are only a few moving pieces
- each piece needs unique interaction or custom logic
- scene meaning matters more than density

This is an important line. Particles are excellent for atmosphere and burst energy. They are not a
replacement for every animated thing in the scene.

## Drawing Particles You Move Yourself

`ParticleEmitter` is two things: particles that move, and a fast way to draw them. The second is
`ParticleBatch`, which it extends, and which draws particles however they are moved:

```haxe
var flies = new ParticleBatch(dot, 200);
addChild(flies);

// each frame
var quads = flies.quads;
for (index in 0...swarm.length)
{
	quads.x[index] = swarm[index].x;
	quads.y[index] = swarm[index].y;
	quads.rotation[index] = swarm[index].heading;
}
quads.count = swarm.length;
flies.setParticlesChanged();
```

`quads` holds an array for each thing a particle has: place, rotation, scale both ways, colour, alpha, and which
texture variant it shows. Reach for it when an emitter's settings don't reach far enough, and Graphaxe Engine's
`gxe.particles` when you want effects with wind, weather and several emitters.

## What The Renderer Can Optimize

Graphaxe can take particle systems down several rendering paths depending on runtime capabilities,
material compatibility, and the texture setup.

The broad idea is:

- one texture is the easiest fast path
- multiple variants can still stay fast when hardware and batching allow it
- variants cut from one atlas page count as one texture, so a sprite sheet is still one draw
- shared texture-array families are especially good for variant-heavy systems
- otherwise Graphaxe can fall back to CPU-side geometry rebuilding

The runtime exposes the checks you care about:

- `supportsParticleInstancing()`
- `supportsTextureArrays()`
- `getMaxBatchTextureSlots()`

You do not need to obsess over these for every tiny effect. You should care when:

- one scene has several large emitters
- one emitter uses many texture variants
- the effect is always on
- you are already tuning draw calls and submission cost

## Real-World Performance Advice

If a particle-heavy scene is underperforming, try these in order:

- reduce `maxParticles` to a number the scene actually reaches
- shorten lifetimes before reducing visual quality elsewhere
- reduce the number of always-on emitters
- keep variant counts reasonable
- prefer one strong emitter over several nearly identical ones
- stop and clear emitters when a scene is inactive

And if you are intentionally pushing lots of variants, check whether your textures can share a
texture-array family. The fleet showcase uses that path to compare exactly these tradeoffs.

## A Few Good Production Tricks

- Prewarm long-lived effects like smoke, mist, and machine ambience so the scene looks settled on
  frame one.
- Use additive particles for energy and normal blending for atmospherics.
- Keep emitter transforms local to the owning layer so scene code stays easy to reason about.
- Use bursts for feedback moments instead of permanently increasing baseline emission.
- Pair particles with a few ordinary images or filters. A glow card plus a small emitter often reads
  better than a giant emitter trying to do all the work alone.

## The Main Habit To Build

Treat particle systems as scene components, not throwaway special effects.

Give them an owner, a lifecycle, a clear capacity budget, and a reason to exist. When you do that,
Graphaxe particles become one of the fastest ways to make a scene feel alive without making the code
fragile.
