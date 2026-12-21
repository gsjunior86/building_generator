# Building Generator

[![Godot 4.7+](https://img.shields.io/badge/Godot-4.7%2B-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/gsjunior86)

A modular 3D building generator for **Godot 4.7+**. Building Generator integrates directly with the Godot editor, allowing you to assemble multi-story buildings from configurable facades without manually placing every wall, window, or architectural detail.

Choose a country and architectural style, combine multiple facades, and adjust the number of floors and columns to create buildings for games, visualizations, and other 3D projects.

## Features

- **Editor integration:** Adds custom `Building` and `Facade` nodes that can be configured directly in the Inspector.
- **Modular construction:** Stack floors, repeat facade columns, and join multiple facades to form complete buildings.
- **Architectural styles:** Includes Brazilian Late Modernism and German Plattenbau asset collections.
- **Ground-floor variants:** Use entrances, shops, garages, and other dedicated ground-floor models where available.
- **Material customization:** Override materials on individual facade and ground-floor mesh surfaces.
- **Architectural details:** Add supported decorative elements such as shutters and air conditioners.
- **Export workflow:** Convert a generated building into a static copy that groups repeated models into `MultiMeshInstance3D` nodes, with a distance-based LOD box and a collision shape.

## Requirements

- Godot **4.7 or newer**

## Installation

1. Copy the `addons/building_generator` directory into your Godot project's `addons` directory.
2. Open **Project > Project Settings > Plugins**.
3. Enable **building_generator**.

## Basic Usage

1. Add a **Building** node to your 3D scene.
2. Add one or more **Facade** nodes as children of the Building.
3. Select a Facade and choose its country, architectural style, and model in the Inspector.
4. Set the Building's floor count and each Facade's column count.
5. Adjust ground-floor models, materials, and optional details as needed.

Facades are positioned next to one another automatically. You can rotate and arrange them to create corners and more complex layouts.

To create an optimized static version, select the Building and click **Export** in the Inspector. The exported copy is added alongside the original Building node.

## Support the Project

If you find Building Generator useful and would like to support its development, you can buy me a coffee:

[Buy Me a Coffee](https://buymeacoffee.com/gsjunior86)
