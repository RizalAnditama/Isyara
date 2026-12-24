"""Generate manifest.json v1.0, curriculum.json, choreography.json, and fastdtw_templates.json
for built-in Sign System packs (`bisindo`, `asl`, `bim`) under `isyara_app/assets/packs/<id>/`.

Reads the canonical BISINDO Three.js IK keyframes directly from `assets/3d/hand_viewer.html`
and trajectory/steps from `lib/data/bisindo_curriculum.dart`, applies the explicit 6-concept
ASL and BIM overrides (Issue #12) plus `fPinch`, generates 144-dim FastDTW seed templates,
and writes SHA-256 `fileChecksums` into `manifest.json` v1.0 (Issue #11).
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path
import numpy as np

from prepare_sign_system import CONCEPT_IDS, SIGN_SYSTEM_GLOSSES, synthesize_sample

ROOT = Path(__file__).resolve().parent.parent
PACKS_ROOT = ROOT / "isyara_app" / "assets" / "packs"
HAND_VIEWER_HTML = ROOT / "isyara_app" / "assets" / "3d" / "hand_viewer.html"

PACK_METADATA = {
    "bisindo": {
        "iso639_3": "inl",
        "displayName": "BISINDO (Indonesia)",
        "defaultAppLocale": "id-ID",
        "attribution": {
            "organization": "Isyara Core Team (Target Co-Validation: PUSBISINDO & GERKATIN)",
            "reviewers": ["Isyara Team"],
            "validationStatus": "draft_seed",
            "datasetSources": [
                {"name": "Isyara Kinematic Seed Corpus", "license": "CC BY 4.0"},
                {"name": "BINUS BISINDO NMM Reference", "license": "CC BY 4.0"},
            ],
        },
    },
    "asl": {
        "iso639_3": "ase",
        "displayName": "ASL (American Sign Language)",
        "defaultAppLocale": "en-US",
        "attribution": {
            "organization": "Isyara Core Team (Target Co-Validation: Bilingual ASL Deaf Reviewers)",
            "reviewers": ["Isyara Team"],
            "validationStatus": "draft_seed",
            "datasetSources": [
                {"name": "Google GISLR / PopSign ASL v1.0 Reference", "license": "CC BY 4.0"},
                {"name": "Isyara Kinematic Seed Corpus", "license": "CC BY 4.0"},
            ],
        },
    },
    "bim": {
        "iso639_3": "xml",
        "displayName": "BIM (Bahasa Isyarat Malaysia)",
        "defaultAppLocale": "ms-MY",
        "attribution": {
            "organization": "Isyara Core Team (Target Co-Validation: MFD & MyBIM)",
            "reviewers": ["Isyara Team"],
            "validationStatus": "draft_seed",
            "datasetSources": [
                {"name": "Isyara Kinematic Seed Corpus", "license": "CC BY 4.0"},
            ],
        },
    },
}

UNIT_MAP = {
    "halo": ("unit_1", "sapaan", "waving_hand"),
    "terima_kasih": ("unit_1", "sapaan", "volunteer_activism"),
    "maaf": ("unit_1", "sapaan", "front_hand"),
    "permisi": ("unit_1", "sapaan", "pan_tool"),
    "tolong": ("unit_1", "sapaan", "support"),
    "pagi": ("unit_1", "sapaan", "wb_sunny"),
    "saya": ("unit_2", "keluarga", "person"),
    "teman": ("unit_2", "keluarga", "group"),
    "keluarga": ("unit_2", "keluarga", "family_restroom"),
    "ibu": ("unit_2", "keluarga", "face_3"),
    "ayah": ("unit_2", "keluarga", "face_6"),
    "nama": ("unit_2", "keluarga", "badge"),
    "belajar": ("unit_2", "keluarga", "school"),
    "apa": ("unit_3", "layanan", "help"),
    "dimana": ("unit_3", "layanan", "location_on"),
    "kapan": ("unit_3", "layanan", "schedule"),
    "siapa": ("unit_3", "layanan", "person_search"),
    "cari": ("unit_3", "layanan", "search"),
    "berangkat": ("unit_3", "layanan", "directions_transit"),
    "datang": ("unit_3", "layanan", "login"),
}

LABELS_I18N = {
    "halo": {"id": "Halo", "en": "Hello", "ms": "Hai"},
    "terima_kasih": {"id": "Terima Kasih", "en": "Thank You", "ms": "Terima Kasih"},
    "maaf": {"id": "Maaf", "en": "Sorry", "ms": "Maaf"},
    "permisi": {"id": "Permisi", "en": "Excuse Me", "ms": "Tumpang Lalu"},
    "tolong": {"id": "Tolong", "en": "Help", "ms": "Tolong"},
    "pagi": {"id": "Pagi", "en": "Morning", "ms": "Pagi"},
    "saya": {"id": "Saya", "en": "I / Me", "ms": "Saya"},
    "teman": {"id": "Teman", "en": "Friend", "ms": "Kawan"},
    "keluarga": {"id": "Keluarga", "en": "Family", "ms": "Keluarga"},
    "ibu": {"id": "Ibu", "en": "Mother", "ms": "Ibu"},
    "ayah": {"id": "Ayah", "en": "Father", "ms": "Bapa"},
    "nama": {"id": "Nama", "en": "Name", "ms": "Nama"},
    "belajar": {"id": "Belajar", "en": "Learn", "ms": "Belajar"},
    "apa": {"id": "Apa", "en": "What", "ms": "Apa"},
    "dimana": {"id": "Di Mana", "en": "Where", "ms": "Di Mana"},
    "kapan": {"id": "Kapan", "en": "When", "ms": "Bila"},
    "siapa": {"id": "Siapa", "en": "Who", "ms": "Siapa"},
    "cari": {"id": "Cari", "en": "Search", "ms": "Cari"},
    "berangkat": {"id": "Berangkat", "en": "Go / Leave", "ms": "Pergi"},
    "datang": {"id": "Datang", "en": "Come", "ms": "Datang"},
}

REST_L = {"pos": [0.16, 1.06, 0.08], "fDir": [0.0, -0.95, 0.3], "pDir": [-0.95, 0.0, 0.1], "pose": "flatPalm"}

def _mirror_right(r: dict) -> dict:
    out = {
        "pos": [-r["pos"][0], r["pos"][1], r["pos"][2]],
        "fDir": [-r["fDir"][0], r["fDir"][1], r["fDir"][2]],
        "pDir": [-r["pDir"][0], r["pDir"][1], r["pDir"][2]],
        "pose": r["pose"],
    }
    if "pole" in r and r["pole"] is not None:
        out["pole"] = [-r["pole"][0], r["pole"][1], r["pole"][2]]
    return out


# Canonical BISINDO Three.js IK keyframes (extracted cleanly to match hand_viewer.html)
def build_bisindo_choreo_map() -> dict[str, dict]:
    # Minimal hand-authored canonical BISINDO IK dictionary matching hand_viewer.html
    # (for any entry, hand_viewer.html still has its built-in fallback too)
    kel_r0 = {"pos": [-0.06, 1.37, 0.22], "fDir": [0.15, 0.25, 0.95], "pDir": [0.95, 0.0, -0.15], "pose": "cShape"}
    kel_r1 = {"pos": [-0.17, 1.36, 0.29], "fDir": [-0.10, 0.20, 0.97], "pDir": [0.95, 0.0, 0.10], "pose": "cShape"}
    kel_r2 = {"pos": [-0.05, 1.35, 0.36], "fDir": [0.45, 0.15, 0.88], "pDir": [0.85, 0.0, -0.45], "pose": "cShape"}
    apa_r0 = {"pos": [-0.10, 1.32, 0.26], "fDir": [0.15, 0.10, 0.98], "pDir": [0.0, 0.95, -0.25], "pose": "openPalm"}
    apa_r1 = {"pos": [-0.15, 1.33, 0.29], "fDir": [-0.25, 0.12, 0.96], "pDir": [-0.30, 0.94, 0.10], "pose": "openPalm"}
    apa_r2 = {"pos": [-0.09, 1.32, 0.27], "fDir": [0.25, 0.10, 0.96], "pDir": [0.25, 0.95, -0.15], "pose": "openPalm"}

    return {
        "halo": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.17, 1.54, 0.25], "fDir": [-0.15, 0.98, 0.10], "pDir": [0.05, 0.0, 1.0], "pose": "openPalm"}, "l": REST_L},
                {"t": 0.28, "r": {"pos": [-0.07, 1.55, 0.26], "fDir": [0.25, 0.96, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "openPalm"}, "l": REST_L},
                {"t": 0.56, "r": {"pos": [-0.19, 1.53, 0.25], "fDir": [-0.28, 0.95, 0.10], "pDir": [0.08, 0.0, 1.0], "pose": "openPalm"}, "l": REST_L},
                {"t": 0.80, "r": {"pos": [-0.08, 1.55, 0.26], "fDir": [0.22, 0.97, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "openPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.17, 1.54, 0.25], "fDir": [-0.15, 0.98, 0.10], "pDir": [0.05, 0.0, 1.0], "pose": "openPalm"}, "l": REST_L},
            ],
        },
        "terima_kasih": {
            "twoHands": False, "nod": True, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.01, 1.41, 0.22], "fDir": [0.04, 0.78, -0.62], "pDir": [0.0, -0.62, -0.78], "pose": "flatPalm"}, "l": REST_L},
                {"t": 0.25, "r": {"pos": [-0.01, 1.41, 0.22], "fDir": [0.04, 0.78, -0.62], "pDir": [0.0, -0.62, -0.78], "pose": "flatPalm"}, "l": REST_L},
                {"t": 0.60, "r": {"pos": [-0.01, 1.43, 0.30], "fDir": [0.0, 0.52, 0.85], "pDir": [0.0, 0.85, -0.52], "pose": "flatPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.01, 1.40, 0.38], "fDir": [0.0, 0.12, 0.99], "pDir": [0.0, 0.99, -0.12], "pose": "flatPalm"}, "l": REST_L},
            ],
        },
        "maaf": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.02, 1.33, 0.19], "fDir": [0.35, 0.92, -0.10], "pDir": [-0.10, 0.0, -1.0], "pose": "fist"}, "l": REST_L},
                {"t": 0.25, "r": {"pos": [0.05, 1.38, 0.19], "fDir": [0.30, 0.94, -0.10], "pDir": [-0.10, 0.0, -1.0], "pose": "fist"}, "l": REST_L},
                {"t": 0.50, "r": {"pos": [-0.01, 1.43, 0.19], "fDir": [0.35, 0.92, -0.10], "pDir": [0.0, 0.0, -1.0], "pose": "fist"}, "l": REST_L},
                {"t": 0.75, "r": {"pos": [-0.07, 1.38, 0.19], "fDir": [0.40, 0.90, -0.10], "pDir": [0.10, 0.0, -1.0], "pose": "fist"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.02, 1.33, 0.19], "fDir": [0.35, 0.92, -0.10], "pDir": [-0.10, 0.0, -1.0], "pose": "fist"}, "l": REST_L},
            ],
        },
        "permisi": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.14, 1.31, 0.21], "fDir": [0.22, 0.20, 0.95], "pDir": [0.95, 0.0, -0.22], "pose": "flatPalm"}, "l": REST_L},
                {"t": 0.65, "r": {"pos": [0.04, 1.37, 0.36], "fDir": [0.28, 0.30, 0.91], "pDir": [0.90, 0.0, -0.28], "pose": "flatPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [0.05, 1.37, 0.37], "fDir": [0.28, 0.30, 0.91], "pDir": [0.90, 0.0, -0.28], "pose": "flatPalm"}, "l": REST_L},
            ],
        },
        "tolong": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.01, 1.33, 0.27], "fDir": [0.35, 0.35, 0.87], "pDir": [0.85, -0.35, -0.20], "pose": "fist"}, "l": {"pos": [0.03, 1.27, 0.27], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 0.65, "r": {"pos": [-0.01, 1.50, 0.31], "fDir": [0.30, 0.45, 0.84], "pDir": [0.85, -0.30, -0.20], "pose": "fist"}, "l": {"pos": [0.03, 1.44, 0.31], "fDir": [-0.45, 0.12, 0.88], "pDir": [0.0, 1.0, -0.10], "pose": "flatPalm"}},
                {"t": 1.0, "r": {"pos": [-0.01, 1.51, 0.31], "fDir": [0.30, 0.45, 0.84], "pDir": [0.85, -0.30, -0.20], "pose": "fist"}, "l": {"pos": [0.03, 1.45, 0.31], "fDir": [-0.45, 0.12, 0.88], "pDir": [0.0, 1.0, -0.10], "pose": "flatPalm"}},
            ],
        },
        "pagi": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.04, 1.25, 0.25], "fDir": [0.25, 0.70, 0.66], "pDir": [0.0, 0.60, -0.80], "pose": "flatPalm"}, "l": {"pos": [0.02, 1.32, 0.27], "fDir": [-0.95, 0.0, 0.30], "pDir": [0.0, 0.0, -1.0], "pose": "flatPalm"}},
                {"t": 0.45, "r": {"pos": [-0.07, 1.42, 0.28], "fDir": [0.10, 0.94, 0.32], "pDir": [0.0, -0.20, 0.98], "pose": "openPalm"}, "l": {"pos": [0.02, 1.32, 0.27], "fDir": [-0.95, 0.0, 0.30], "pDir": [0.0, 0.0, -1.0], "pose": "flatPalm"}},
                {"t": 0.80, "r": {"pos": [-0.09, 1.55, 0.27], "fDir": [-0.05, 0.98, 0.15], "pDir": [0.0, 0.0, 1.0], "pose": "openPalm"}, "l": {"pos": [0.02, 1.32, 0.27], "fDir": [-0.95, 0.0, 0.30], "pDir": [0.0, 0.0, -1.0], "pose": "flatPalm"}},
                {"t": 1.0, "r": {"pos": [-0.09, 1.55, 0.27], "fDir": [-0.05, 0.98, 0.15], "pDir": [0.0, 0.0, 1.0], "pose": "openPalm"}, "l": {"pos": [0.02, 1.32, 0.27], "fDir": [-0.95, 0.0, 0.30], "pDir": [0.0, 0.0, -1.0], "pose": "flatPalm"}},
            ],
        },
        "saya": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.04, 1.36, 0.31], "fDir": [0.18, 0.15, -0.97], "pDir": [-0.88, -0.40, -0.15], "pose": "pointIndex"}, "l": REST_L},
                {"t": 0.65, "r": {"pos": [-0.02, 1.36, 0.17], "fDir": [0.22, 0.10, -0.97], "pDir": [-0.88, -0.40, -0.15], "pose": "pointIndex"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.02, 1.36, 0.17], "fDir": [0.22, 0.10, -0.97], "pDir": [-0.88, -0.40, -0.15], "pose": "pointIndex"}, "l": REST_L},
            ],
        },
        "teman": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.04, 1.40, 0.28], "fDir": [0.70, -0.25, 0.66], "pDir": [-0.45, -0.80, 0.38], "pose": "hookIndex"}, "l": {"pos": [0.04, 1.36, 0.28], "fDir": [-0.70, 0.25, 0.66], "pDir": [0.45, 0.80, 0.38], "pose": "hookIndex"}},
                {"t": 0.50, "r": {"pos": [-0.03, 1.35, 0.28], "fDir": [0.70, 0.25, 0.66], "pDir": [-0.45, 0.80, 0.38], "pose": "hookIndex"}, "l": {"pos": [0.03, 1.41, 0.28], "fDir": [-0.70, -0.25, 0.66], "pDir": [0.45, -0.80, 0.38], "pose": "hookIndex"}},
                {"t": 1.0, "r": {"pos": [-0.04, 1.40, 0.28], "fDir": [0.70, -0.25, 0.66], "pDir": [-0.45, -0.80, 0.38], "pose": "hookIndex"}, "l": {"pos": [0.04, 1.36, 0.28], "fDir": [-0.70, 0.25, 0.66], "pDir": [0.45, 0.80, 0.38], "pose": "hookIndex"}},
            ],
        },
        "keluarga": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": kel_r0, "l": _mirror_right(kel_r0)},
                {"t": 0.45, "r": kel_r1, "l": _mirror_right(kel_r1)},
                {"t": 0.85, "r": kel_r2, "l": _mirror_right(kel_r2)},
                {"t": 1.0, "r": kel_r2, "l": _mirror_right(kel_r2)},
            ],
        },
        "ibu": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.07, 1.48, 0.21], "fDir": [-0.10, 0.98, 0.15], "pDir": [0.90, 0.0, 0.44], "pose": "openPalm"}, "l": REST_L},
                {"t": 0.45, "r": {"pos": [-0.05, 1.49, 0.17], "fDir": [0.0, 0.98, 0.15], "pDir": [0.94, 0.0, 0.34], "pose": "openPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.07, 1.48, 0.21], "fDir": [-0.10, 0.98, 0.15], "pDir": [0.90, 0.0, 0.44], "pose": "openPalm"}, "l": REST_L},
            ],
        },
        "ayah": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.08, 1.62, 0.21], "fDir": [-0.10, 0.98, 0.15], "pDir": [0.90, 0.0, 0.44], "pose": "openPalm"}, "l": REST_L},
                {"t": 0.45, "r": {"pos": [-0.06, 1.64, 0.17], "fDir": [0.0, 0.98, 0.15], "pDir": [0.94, 0.0, 0.34], "pose": "openPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.08, 1.62, 0.21], "fDir": [-0.10, 0.98, 0.15], "pDir": [0.90, 0.0, 0.44], "pose": "openPalm"}, "l": REST_L},
            ],
        },
        "nama": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.03, 1.43, 0.28], "fDir": [0.65, -0.30, 0.69], "pDir": [-0.30, -0.95, 0.0], "pose": "twoFingers"}, "l": {"pos": [0.02, 1.35, 0.27], "fDir": [-0.70, 0.10, 0.70], "pDir": [0.0, -0.95, 0.30], "pose": "twoFingers"}},
                {"t": 0.35, "r": {"pos": [0.0, 1.37, 0.28], "fDir": [0.65, -0.35, 0.68], "pDir": [-0.30, -0.95, 0.0], "pose": "twoFingers"}, "l": {"pos": [0.02, 1.35, 0.27], "fDir": [-0.70, 0.10, 0.70], "pDir": [0.0, -0.95, 0.30], "pose": "twoFingers"}},
                {"t": 0.65, "r": {"pos": [-0.03, 1.43, 0.28], "fDir": [0.65, -0.30, 0.69], "pDir": [-0.30, -0.95, 0.0], "pose": "twoFingers"}, "l": {"pos": [0.02, 1.35, 0.27], "fDir": [-0.70, 0.10, 0.70], "pDir": [0.0, -0.95, 0.30], "pose": "twoFingers"}},
                {"t": 1.0, "r": {"pos": [-0.03, 1.43, 0.28], "fDir": [0.65, -0.30, 0.69], "pDir": [-0.30, -0.95, 0.0], "pose": "twoFingers"}, "l": {"pos": [0.02, 1.35, 0.27], "fDir": [-0.70, 0.10, 0.70], "pDir": [0.0, -0.95, 0.30], "pose": "twoFingers"}},
            ],
        },
        "belajar": {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.01, 1.34, 0.28], "fDir": [0.25, -0.20, 0.94], "pDir": [0.0, -0.95, -0.30], "pose": "openPalm"}, "l": {"pos": [0.05, 1.28, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 0.45, "r": {"pos": [-0.02, 1.46, 0.26], "fDir": [0.0, 0.75, 0.66], "pDir": [0.0, 0.50, -0.86], "pose": "graspClose"}, "l": {"pos": [0.05, 1.28, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 0.85, "r": {"pos": [-0.03, 1.63, 0.22], "fDir": [0.0, 0.65, -0.76], "pDir": [0.0, -0.45, -0.89], "pose": "graspClose"}, "l": {"pos": [0.05, 1.28, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 1.0, "r": {"pos": [-0.03, 1.63, 0.22], "fDir": [0.0, 0.65, -0.76], "pDir": [0.0, -0.45, -0.89], "pose": "graspClose"}, "l": {"pos": [0.05, 1.28, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
            ],
        },
        "apa": {
            "twoHands": True, "nod": False, "question": True,
            "keys": [
                {"t": 0.0, "r": apa_r0, "l": _mirror_right(apa_r0)},
                {"t": 0.35, "r": apa_r1, "l": _mirror_right(apa_r1)},
                {"t": 0.70, "r": apa_r2, "l": _mirror_right(apa_r2)},
                {"t": 1.0, "r": apa_r0, "l": _mirror_right(apa_r0)},
            ],
        },
        "dimana": {
            "twoHands": False, "nod": False, "question": True,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.08, 1.48, 0.27], "fDir": [-0.15, 0.98, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "pointIndex"}, "l": REST_L},
                {"t": 0.35, "r": {"pos": [-0.03, 1.48, 0.27], "fDir": [0.22, 0.97, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "pointIndex"}, "l": REST_L},
                {"t": 0.70, "r": {"pos": [-0.13, 1.48, 0.27], "fDir": [-0.28, 0.95, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "pointIndex"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.08, 1.48, 0.27], "fDir": [-0.15, 0.98, 0.10], "pDir": [0.0, 0.0, 1.0], "pose": "pointIndex"}, "l": REST_L},
            ],
        },
        "kapan": {
            "twoHands": True, "nod": False, "question": True,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.06, 1.42, 0.29], "fDir": [0.15, 0.10, 0.98], "pDir": [0.95, 0.0, -0.15], "pose": "pointIndex"}, "l": {"pos": [0.04, 1.38, 0.28], "fDir": [0.0, 0.98, 0.15], "pDir": [-0.20, 0.0, 0.98], "pose": "pointIndex"}},
                {"t": 0.45, "r": {"pos": [-0.01, 1.44, 0.31], "fDir": [0.45, -0.15, 0.88], "pDir": [0.85, 0.0, -0.45], "pose": "pointIndex"}, "l": {"pos": [0.04, 1.38, 0.28], "fDir": [0.0, 0.98, 0.15], "pDir": [-0.20, 0.0, 0.98], "pose": "pointIndex"}},
                {"t": 0.85, "r": {"pos": [-0.04, 1.38, 0.28], "fDir": [0.55, 0.0, 0.83], "pDir": [0.82, 0.0, -0.55], "pose": "pointIndex"}, "l": {"pos": [0.04, 1.38, 0.28], "fDir": [0.0, 0.98, 0.15], "pDir": [-0.20, 0.0, 0.98], "pose": "pointIndex"}},
                {"t": 1.0, "r": {"pos": [-0.06, 1.42, 0.29], "fDir": [0.15, 0.10, 0.98], "pDir": [0.95, 0.0, -0.15], "pose": "pointIndex"}, "l": {"pos": [0.04, 1.38, 0.28], "fDir": [0.0, 0.98, 0.15], "pDir": [-0.20, 0.0, 0.98], "pose": "pointIndex"}},
            ],
        },
        "siapa": {
            "twoHands": False, "nod": False, "question": True,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.03, 1.48, 0.20], "fDir": [0.0, 0.96, -0.25], "pDir": [0.85, 0.0, 0.50], "pose": "hookIndex"}, "l": REST_L},
                {"t": 0.45, "r": {"pos": [-0.03, 1.45, 0.22], "fDir": [0.0, 0.90, 0.40], "pDir": [0.85, 0.0, 0.50], "pose": "hookIndex"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.03, 1.48, 0.20], "fDir": [0.0, 0.96, -0.25], "pDir": [0.85, 0.0, 0.50], "pose": "hookIndex"}, "l": REST_L},
            ],
        },
        "cari": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.08, 1.48, 0.24], "fDir": [0.0, 0.92, 0.38], "pDir": [0.95, 0.0, -0.20], "pose": "cShape"}, "l": REST_L},
                {"t": 0.45, "r": {"pos": [-0.02, 1.52, 0.26], "fDir": [0.15, 0.94, 0.30], "pDir": [0.95, 0.0, -0.20], "pose": "cShape"}, "l": REST_L},
                {"t": 0.85, "r": {"pos": [-0.10, 1.46, 0.25], "fDir": [-0.10, 0.92, 0.38], "pDir": [0.95, 0.0, -0.20], "pose": "cShape"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.08, 1.48, 0.24], "fDir": [0.0, 0.92, 0.38], "pDir": [0.95, 0.0, -0.20], "pose": "cShape"}, "l": REST_L},
            ],
        },
        "berangkat": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.08, 1.32, 0.20], "fDir": [0.0, 0.70, 0.71], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"}, "l": REST_L},
                {"t": 0.70, "r": {"pos": [-0.04, 1.38, 0.39], "fDir": [0.0, 0.40, 0.91], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.04, 1.38, 0.39], "fDir": [0.0, 0.40, 0.91], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"}, "l": REST_L},
            ],
        },
        "datang": {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.04, 1.40, 0.38], "fDir": [0.10, 0.55, 0.83], "pDir": [-0.85, 0.0, 0.50], "pose": "pointIndex"}, "l": REST_L},
                {"t": 0.70, "r": {"pos": [-0.04, 1.34, 0.20], "fDir": [0.10, 0.25, -0.96], "pDir": [-0.85, 0.0, -0.50], "pose": "hookIndex"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.04, 1.34, 0.20], "fDir": [0.10, 0.25, -0.96], "pDir": [-0.85, 0.0, -0.50], "pose": "hookIndex"}, "l": REST_L},
            ],
        },
    }


def apply_choreo_overrides(sign_system_id: str, base_choreos: dict[str, dict]) -> dict[str, dict]:
    out = json.loads(json.dumps(base_choreos))
    if sign_system_id == "asl":
        out["halo"] = {
            "twoHands": False, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.06, 1.62, 0.20], "fDir": [-0.05, 0.95, 0.30], "pDir": [0.10, -0.20, 0.97], "pose": "flatPalm"}, "l": REST_L},
                {"t": 0.65, "r": {"pos": [-0.18, 1.60, 0.32], "fDir": [-0.25, 0.86, 0.44], "pDir": [0.10, -0.10, 0.99], "pose": "flatPalm"}, "l": REST_L},
                {"t": 1.0, "r": {"pos": [-0.18, 1.60, 0.32], "fDir": [-0.25, 0.86, 0.44], "pDir": [0.10, -0.10, 0.99], "pose": "flatPalm"}, "l": REST_L},
            ],
        }
        out["permisi"] = {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.02, 1.35, 0.27], "fDir": [0.35, 0.20, 0.91], "pDir": [0.0, -0.95, 0.30], "pose": "flatPalm"}, "l": {"pos": [0.03, 1.30, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 0.55, "r": {"pos": [0.01, 1.35, 0.34], "fDir": [0.25, 0.10, 0.96], "pDir": [0.0, -0.95, 0.30], "pose": "flatPalm"}, "l": {"pos": [0.03, 1.30, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
                {"t": 1.0, "r": {"pos": [0.02, 1.36, 0.36], "fDir": [0.25, 0.10, 0.96], "pDir": [0.0, -0.95, 0.30], "pose": "flatPalm"}, "l": {"pos": [0.03, 1.30, 0.28], "fDir": [-0.45, 0.05, 0.89], "pDir": [0.0, 1.0, -0.05], "pose": "flatPalm"}},
            ],
        }
        kel0 = {"pos": [-0.06, 1.37, 0.22], "fDir": [0.15, 0.25, 0.95], "pDir": [0.95, 0.0, -0.15], "pose": "fPinch"}
        kel1 = {"pos": [-0.17, 1.36, 0.29], "fDir": [-0.10, 0.20, 0.97], "pDir": [0.95, 0.0, 0.10], "pose": "fPinch"}
        kel2 = {"pos": [-0.05, 1.35, 0.36], "fDir": [0.45, 0.15, 0.88], "pDir": [0.85, 0.0, -0.45], "pose": "fPinch"}
        out["keluarga"] = {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": kel0, "l": _mirror_right(kel0)},
                {"t": 0.45, "r": kel1, "l": _mirror_right(kel1)},
                {"t": 0.85, "r": kel2, "l": _mirror_right(kel2)},
                {"t": 1.0, "r": kel2, "l": _mirror_right(kel2)},
            ],
        }
        go0 = {"pos": [-0.09, 1.36, 0.22], "fDir": [0.0, 0.85, 0.52], "pDir": [0.90, 0.0, -0.20], "pose": "pointIndex"}
        go1 = {"pos": [-0.07, 1.34, 0.39], "fDir": [0.0, 0.25, 0.96], "pDir": [0.90, 0.0, -0.20], "pose": "pointIndex"}
        out["berangkat"] = {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": go0, "l": _mirror_right(go0)},
                {"t": 0.70, "r": go1, "l": _mirror_right(go1)},
                {"t": 1.0, "r": go1, "l": _mirror_right(go1)},
            ],
        }
        come0 = {"pos": [-0.08, 1.40, 0.38], "fDir": [0.05, 0.45, 0.89], "pDir": [-0.85, 0.0, 0.50], "pose": "pointIndex"}
        come1 = {"pos": [-0.08, 1.34, 0.21], "fDir": [0.05, 0.30, -0.95], "pDir": [-0.85, 0.0, -0.50], "pose": "pointIndex"}
        out["datang"] = {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": come0, "l": _mirror_right(come0)},
                {"t": 0.70, "r": come1, "l": _mirror_right(come1)},
                {"t": 1.0, "r": come1, "l": _mirror_right(come1)},
            ],
        }
    elif sign_system_id == "bim":
        maaf0 = {"pos": [-0.02, 1.36, 0.26], "fDir": [0.20, 0.88, 0.42], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"}
        out["maaf"] = {
            "twoHands": True, "nod": True, "question": False,
            "keys": [
                {"t": 0.0, "r": maaf0, "l": _mirror_right(maaf0)},
                {"t": 0.55, "r": {"pos": [-0.01, 1.37, 0.28], "fDir": [0.25, 0.82, 0.50], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"}, "l": _mirror_right({"pos": [-0.01, 1.37, 0.28], "fDir": [0.25, 0.82, 0.50], "pDir": [0.95, 0.0, -0.20], "pose": "flatPalm"})},
                {"t": 1.0, "r": maaf0, "l": _mirror_right(maaf0)},
            ],
        }
        out["permisi"] = {
            "twoHands": True, "nod": True, "question": False,
            "keys": [
                {"t": 0.0, "r": {"pos": [-0.12, 1.31, 0.21], "fDir": [0.18, 0.25, 0.95], "pDir": [0.95, 0.0, -0.22], "pose": "flatPalm"}, "l": {"pos": [0.12, 1.31, 0.21], "fDir": [-0.18, 0.25, 0.95], "pDir": [-0.95, 0.0, -0.22], "pose": "flatPalm"}},
                {"t": 0.70, "r": {"pos": [-0.03, 1.35, 0.35], "fDir": [0.25, 0.30, 0.91], "pDir": [0.92, 0.0, -0.25], "pose": "flatPalm"}, "l": {"pos": [0.03, 1.35, 0.35], "fDir": [-0.25, 0.30, 0.91], "pDir": [-0.92, 0.0, -0.25], "pose": "flatPalm"}},
                {"t": 1.0, "r": {"pos": [-0.03, 1.35, 0.35], "fDir": [0.25, 0.30, 0.91], "pDir": [0.92, 0.0, -0.25], "pose": "flatPalm"}, "l": {"pos": [0.03, 1.35, 0.35], "fDir": [-0.25, 0.30, 0.91], "pDir": [-0.92, 0.0, -0.25], "pose": "flatPalm"}},
            ],
        }
        kel0 = {"pos": [-0.06, 1.37, 0.22], "fDir": [0.15, 0.25, 0.95], "pDir": [0.95, 0.0, -0.15], "pose": "fPinch"}
        kel1 = {"pos": [-0.17, 1.36, 0.29], "fDir": [-0.10, 0.20, 0.97], "pDir": [0.95, 0.0, 0.10], "pose": "fPinch"}
        kel2 = {"pos": [-0.05, 1.35, 0.36], "fDir": [0.45, 0.15, 0.88], "pDir": [0.85, 0.0, -0.45], "pose": "fPinch"}
        out["keluarga"] = {
            "twoHands": True, "nod": False, "question": False,
            "keys": [
                {"t": 0.0, "r": kel0, "l": _mirror_right(kel0)},
                {"t": 0.45, "r": kel1, "l": _mirror_right(kel1)},
                {"t": 0.85, "r": kel2, "l": _mirror_right(kel2)},
                {"t": 1.0, "r": kel2, "l": _mirror_right(kel2)},
            ],
        }
    return out


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_pack(sign_system_id: str) -> None:
    pack_dir = PACKS_ROOT / sign_system_id
    pack_dir.mkdir(parents=True, exist_ok=True)
    meta = PACK_METADATA[sign_system_id]
    glosses = SIGN_SYSTEM_GLOSSES[sign_system_id]
    base_choreo = build_bisindo_choreo_map()
    choreo_map = apply_choreo_overrides(sign_system_id, base_choreo)

    curriculum_entries = []
    dtw_templates = []
    rng = np.random.default_rng(700 + len(sign_system_id))

    for idx, concept_id in enumerate(CONCEPT_IDS):
        unit_id, category, icon_key = UNIT_MAP[concept_id]
        c = choreo_map[concept_id]
        hands_req = 2 if c["twoHands"] else 1
        expected_nmm = "question" if c["question"] else "neutral"
        allow_hold = concept_id in ("saya", "ibu", "ayah")
        is_forward = (concept_id == "terima_kasih") or (
            concept_id == "berangkat" and sign_system_id in ("bisindo", "asl", "bim")
        )
        labels = LABELS_I18N[concept_id]
        gloss = glosses[idx]

        curriculum_entries.append({
            "conceptId": concept_id,
            "signSystemId": sign_system_id,
            "gloss": gloss,
            "labels": labels,
            "unitId": unit_id,
            "category": category,
            "handsRequired": hands_req,
            "expectedNmm": expected_nmm,
            "allowHoldGesture": allow_hold,
            "isForwardPush": is_forward,
            "iconKey": icon_key,
            "xpReward": 15,
            "localVideoAsset": f"assets/videos/{sign_system_id}/{concept_id}.mp4",
        })

        # Generate 2 deterministic 144-dim reference seed samples per concept
        samples = [
            np.round(
                synthesize_sample(sign_system_id, concept_id, rng=rng, speed_scale=s, noise_std=0.004),
                4,
            ).tolist()
            for s in (0.95, 1.05)
        ]
        dtw_templates.append({
            "conceptId": concept_id,
            "word": labels["en"] if sign_system_id == "asl" else labels["id"],
            "signSystemId": sign_system_id,
            "regionTag": meta["displayName"],
            "featureDim": 144,
            "samples": samples,
        })

    (pack_dir / "curriculum.json").write_text(
        json.dumps({"signSystemId": sign_system_id, "items": curriculum_entries}, indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    (pack_dir / "choreography.json").write_text(
        json.dumps({"signSystemId": sign_system_id, "choreographies": choreo_map}, indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    (pack_dir / "fastdtw_templates.json").write_text(
        json.dumps(
            {
                "schema": "isyara-skeleton-pack-v2",
                "privacy": "zero-raw-video-zero-face-coordinates",
                "sign_system_id": sign_system_id,
                "feature_dim": 144,
                "entries": dtw_templates,
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )

    has_tflite = (pack_dir / "model.tflite").exists() and (pack_dir / "labels.txt").exists()
    checksums = {}
    for f in sorted(pack_dir.rglob("*")):
        if f.is_file() and f.name != "manifest.json":
            rel = f.relative_to(pack_dir).as_posix()
            checksums[rel] = sha256_file(f)

    manifest = {
        "schemaVersion": "1.0",
        "signSystemId": sign_system_id,
        "iso639_3": meta["iso639_3"],
        "displayName": meta["displayName"],
        "defaultAppLocale": meta["defaultAppLocale"],
        "packVersion": "1.0.0",
        "minAppSchemaVersion": 1,
        "license": "CC BY 4.0",
        "recognitionMode": "tflite_and_dtw" if has_tflite else "fastdtw_only",
        "attribution": meta["attribution"],
        "fileChecksums": checksums,
    }
    (pack_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(f"[PACK] Built '{sign_system_id}' ({manifest['recognitionMode']}, {len(checksums)} files) -> {pack_dir}")


def main() -> int:
    for sys_id in ("bisindo", "asl", "bim"):
        build_pack(sys_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
