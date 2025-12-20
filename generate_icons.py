from PIL import Image, ImageDraw

import os

# Icônes à générer
icons = [
    {"name": "micro", "color": (138, 43, 226), "pictogram": "icons/micro.png"},        # violet
    {"name": "tasks", "color": (255, 87, 34), "pictogram": "icons/tasks.png"},         # orange
    {"name": "agenda", "color": (0, 188, 212), "pictogram": "icons/agenda.png"},       # bleu clair
    {"name": "priorities", "color": (0, 200, 83), "pictogram": "icons/priorities.png"} # vert
]

# Résolutions Android
sizes = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

for icon in icons:
    for density, size in sizes.items():
        # Créer une image ronde colorée
        image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        draw = ImageDraw.Draw(image)
        draw.ellipse((0, 0, size, size), fill=icon["color"])

        # Charger et coller l’icône blanche centrée
        pictogram = Image.open(icon["pictogram"]).convert("RGBA")
        pictogram = pictogram.resize((int(size * 0.6), int(size * 0.6)), Image.LANCZOS)
        offset = ((size - pictogram.width) // 2, (size - pictogram.height) // 2)
        image.paste(pictogram, offset, pictogram)

        # Dossier de sortie
        output_dir = f"android/app/src/main/res/mipmap-{density}"
        os.makedirs(output_dir, exist_ok=True)

        filename = f"ic_{icon['name']}_round.png"
        path = os.path.join(output_dir, filename)
        image.save(path, "PNG")
        print(f"✅ {filename} créé dans {output_dir}")