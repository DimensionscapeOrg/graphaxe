# Regional Texture Uploads

How only the changed part of a texture is sent to the graphics card: a letter added to a font's page, or a rectangle of a
picture in a `TextureTree`. For what the pages themselves are, see [Glyph Pages](glyph-pages.md), and for textures
that a renderer of your own reads or places, [Borrowed texture placement](texture-placement.md).

## Font pages

Tracked raster writes refresh only the dirty region of an independently resident font page,
keeping its existing CPU pixel storage and shared GPU payload. This applies to ordinary 2D font
textures as well as font-array layers; no sprite tree or external residency manager is required.
The existing low-level texture update journal lets compatible OpenGL textures upload that region
without reallocating their storage. Replaced bitmaps, dimension/alpha changes and untracked
revisions still request a full refresh. Vulkan also uses tracked regional writes
for compatible CPU-backed 2D textures and array layers. Initial rasterization and newly resident
pages still require pixel copies/uploads.

## Pages of a tree

`updateBitmapDataRegion(id, bitmap, rect)` accepts an integer, entry-local native-pixel dirty
rectangle. Interior changes replace only that region; boundary changes refresh the entry's
extrusion. OpenGL and Vulkan can refresh compatible raw, unmipmapped CPU-backed layers without
rebuilding their array family. Source journals are non-consuming; each GPU consumer keeps its own
revision cursor. A member that is new or replaced is sent whole, by itself; other storage and missing history retain the full
path. Vulkan packs dirty regions into fence-lived staging storage and scopes barriers/copies to
each affected layer, preserving neighboring pixels and bindings. Initial residency still uploads
the complete resource; regional writes reduce update bytes, not draw calls or packing-policy cost.

Glyph writes to a page that is in a tree record a bounded, coalesced dirty rectangle. Interior edits copy only that
rectangle; source-boundary edits refresh the block and extrusion. Missing history or untracked
bitmap revisions safely refresh the complete block. CPU updates replace pixels without blending.

OpenGL updates existing 2D textures/array layers with subimage writes when dimensions, membership,
alpha/mip policy and tracked history permit. Multiple contexts retain independent revision cursors;
full replacement and mipmapped arrays keep the full-refresh path, and a page that is new to an array is sent whole, by itself. Changes far apart on a page are
uploaded apart, not with everything that lies between them. Vulkan uses the same generic source journal with its own revision cursors. Compatible raw,
unmipmapped 2D/array edits upload tightly packed regions into the existing image, preserving views,
samplers and unaffected pixels/layers. Multiple dirty layers share one staging allocation; unchanged
arrays do not allocate a new update list on each use. In-flight staging and replaced images survive
until command completion. Changes to the storage or the number of layers, full replacement, mipmapped updates and
missing history retain the existing full path; compressed and render-target array support is not
extended. This is not font-specific backend policy, zero-copy rasterization or fewer GPU draws.

`TextureRegionalUploadTest` covers independent consumers, sparse layers, full-path guards,
captured-revision acknowledgement, family release and scoped Vulkan copy/barrier recording.
The opt-in [native Vulkan oracle](../tests/native/vulkan-regions/README.md) additionally checks
real GPU bytes, active-pass ordering and deferred lifetimes. It does not certify validation-layer
coverage or whole-frame performance.
