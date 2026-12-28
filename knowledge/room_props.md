# Room props and decor models (made by `parts`, placed by `world`)

Frame: the bench room of world_geo.gd. Floor y = -0.86, bench top y = -0.012, rear wall face z = -0.47,
left wall face x = -1.57. Every GLB faces +Z (toward the default camera); rotate around Y if needed.
Sizes are width(x) x height(y) x depth(z) in metres. All GLBs are static meshes (no nodes to animate,
except `FAN_*` rotors where noted). Light strips and screens are unlit materials (always glow).

## models/room/*.glb (workshop levels = Game.home)
Origin = centre of the footprint ON THE FLOOR (place at y = -0.86). "wall" items: origin on the floor
directly under them, back face at local z = 0 (place at z = -0.47).

| file | level | size | suggested position (x, y, z) |
|---|---|---|---|
| bed_corner.glb | 0 | 0.72 x 0.95 x 1.50 | (-1.19, -0.86, 0.29) |
| nightstand.glb | 0 | 0.36 x 0.96 x 0.30 | (1.00, -0.86, -0.30) |
| curtains.glb (wall, around the window) | 0 | 0.92 x 1.94 x 0.07 | (-1.00, -0.86, -0.47) |
| guitar.glb (leans back) | 0 | 0.34 x 1.02 x 0.20 | (-0.72, -0.86, -0.38) |
| garage_shelves.glb | 1 | 0.80 x 1.90 x 0.36 | (1.14, -0.86, -0.29) |
| tool_chest.glb | 1 | 0.62 x 1.00 x 0.38 | (-1.18, -0.86, -0.24) |
| tire_stack.glb | 1 | 0.56 x 0.56 x 0.56 | (-1.18, -0.86, 0.45) |
| shop_counter.glb (with register) | 2 | 0.96 x 1.08 x 0.42 | (-1.14, -0.86, -0.20) |
| display_case.glb (boxed parts behind glass) | 2 | 0.56 x 1.72 x 0.30 | (1.10, -0.86, -0.31) |
| service_rack.glb | 3 | 0.56 x 1.76 x 0.45 | (1.12, -0.86, -0.24) |
| esd_station.glb (side table, solder, microscope) | 3 | 0.78 x 1.32 x 0.46 | (-1.20, -0.86, -0.20) |
| studio_desk.glb (two monitors, speakers) | 4 | 1.00 x 1.32 x 0.50 | (-1.24, -0.86, -0.18) |
| wall_screen.glb (wall, dashboard) | 4 | 0.72 x 1.80 x 0.05 (screen 0.72 x 0.42 near the top) | (1.14, -0.86, -0.47) |

## models/decor/<decor id>.glb
Origin: "wall" = centre of the back face (on the wall), "base" = centre of the bottom (on desk/shelf/floor).

| id | origin | size | slot kind | suggested position |
|---|---|---|---|---|
| poster_retro | wall | 0.30 x 0.42 x 0.015 | wall | wall_l (-0.40, 1.34, -0.47) |
| poster_chip | wall | 0.30 x 0.42 x 0.015 | wall | wall_r (0.34, 1.34, -0.47) |
| neon_pc | wall | 0.42 x 0.30 x 0.04 | wall | wall_r (0.34, 1.34, -0.47) |
| clock_wall | wall | 0.24 x 0.24 x 0.04 | wall | wall_l (-0.40, 1.30, -0.47) |
| shelf_books | base (stands on a shelf; has its own thin board) | 0.36 x 0.16 x 0.11 | shelf | (0.02, 0.945, -0.39), hide the built-in boxes there |
| shelf_trophies | base (own thin board) | 0.36 x 0.18 x 0.11 | shelf | (0.02, 0.945, -0.39) |
| plant_desk | base | 0.13 x 0.22 x 0.13 | desk | desk_l (-0.40, -0.012, -0.26) |
| cat_figure | base | 0.10 x 0.15 x 0.09 | desk | desk_r (0.40, -0.012, -0.27) |
| mug | base | 0.12 x 0.10 x 0.09 | desk | desk_r (0.36, -0.012, -0.25) |
| radio_set | base | 0.25 x 0.16 x 0.09 | desk | desk_l (-0.42, -0.012, -0.29) |
| lamp_arch | base | reach: head at (-0.19, +0.45, +0.14) from the base | lamp | replace the built-in lamp at (0.62, -0.012, -0.22) |
| lamp_led | base | 0.16 x 0.43, light bar reaching toward -X | lamp | (0.62, -0.012, -0.22) |
| mat_red | base (top at +0.0035) | 0.78 x 0.0035 x 0.50 | mat | (0.03, -0.012, 0.05), replaces the built-in mat |
| mat_circuit | base (top at +0.0035) | 0.78 x 0.0035 x 0.50 | mat | (0.03, -0.012, 0.05) |
| chair_pro | base | 0.64 x 1.16 x 0.62 (seat top 0.50) | floor | (-0.98, -0.86, 0.40), replaces the stool |
| robot_floor | base | 0.34 x 0.72 x 0.30 | floor | (-0.92, -0.86, 0.45) |
