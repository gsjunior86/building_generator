# Interior Mapping Tools

Python utilities for creating content for the parallax interior shader
(`../shaders/interior_shader.gdshader`).

## Setup

Requires **Python 3.9 or newer** and two packages:

```bash
pip install -r requirements.txt
```

## `pano_to_atlas.py`

Converts an **equirectangular panorama** (rendered in Blender, or any other
DCC) into the 3x2 cubemap atlas the shader samples.

Atlas layout (face size N, atlas 3N x 2N):

```
top row:    +X wall   | +Y ceiling | +Z wall
bottom row: -X wall   | -Y floor   | -Z wall
```

The shader's room box is x in [-depth, 0], z in [-width, 0],
y in [-height, 0], with +X being the window side and -X the far wall.
**In the panorama, the horizontal center must face the far wall (-X)**;
the left/right edges face the window side (+X). If your render is oriented
differently, use `--rotate` to fix it.

### Usage

```bash
python3 pano_to_atlas.py room_pano.png ../textures/room_atlas.png \
    --face-size 512 --room 8 8.75 2.7
```

### Options

| Option | Default | Description |
|---|---|---|
| `--face-size N` | 512 | Pixels per face. The atlas is always 3N x 2N. Limited by the panorama resolution; 512 is right for a 2048x1024 pano. |
| `--room DEPTH WIDTH HEIGHT` | 2 2 2 | Room proportions, matching the shader's `depth`, `width`, `height` uniforms (only the ratios matter). Wrong values cause distortion, never seams. |
| `--rotate DEGREES` | 0 | Rotates the panorama around the vertical axis so its center faces the far wall. Positive shifts content right. |

Use the same script for the emission atlas: render the panorama's **Emit
pass** (Cycles: View Layer -> Passes -> Light -> Emit) and convert it with
the same `--room` values.

### Importing the atlas in Godot

In the Import dock for the generated texture, set:

- **Compress -> Mode: Lossless**
- **Mipmaps -> Generate: Off**

then Reimport. Compression and mipmaps average pixels across face
boundaries and produce visible seam lines.

## `render_apartment_pano.py`

Self-contained test asset generator: a small numpy raycaster that renders
an equirectangular panorama of a fictional Brazilian apartment (no Blender
needed). Useful for verifying the pipeline end to end.

```bash
python3 render_apartment_pano.py ../textures/apartment_test_pano.png
python3 pano_to_atlas.py ../textures/apartment_test_pano.png \
    ../textures/apartment_test_atlas.png --room 1.98 2.4 1.84
```

(The apartment's proportions — 1.98 x 2.4 x 1.84 — are hardcoded in the
script.)
