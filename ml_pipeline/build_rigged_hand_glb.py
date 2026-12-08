"""Build an anatomically sculpted, rigged & skinned 3D Right Hand model (glTF 2.0 GLB).

Produces `isyara_app/assets/3d/isyara_hand_rigged.glb` with:
- 17 hierarchical skeletal joints:
  0: Forearm -> 1: Wrist ->
  2..4:  Thumb1 -> Thumb2 -> Thumb3
  5..7:  Index1 -> Index2 -> Index3
  8..10: Middle1 -> Middle2 -> Middle3
  11..13: Ring1 -> Ring2 -> Ring3
  14..16: Pinky1 -> Pinky2 -> Pinky3
- Smooth Linear Blend Skinning (LBS) across joints so fingers & thumb curl naturally.
- Double-checkable glTF 2.0 binary formatting (4-byte aligned JSON & BIN chunks).
"""

from __future__ import annotations

import json
import math
import struct
from pathlib import Path
import numpy as np


BONE_SPECS = [
    # (name, parent_idx, local_translation, world_pos_computed_below)
    ("Forearm", -1, (0.0, -0.055, 0.0)),
    ("Wrist", 0, (0.0, 0.055, 0.0)),
    # Thumb: radial side (+X in right-hand palm-facing camera space)
    ("Thumb1", 1, (0.030, 0.022, 0.012)),
    ("Thumb2", 2, (0.022, 0.024, 0.008)),
    ("Thumb3", 3, (0.015, 0.020, 0.004)),
    # Index
    ("Index1", 1, (0.026, 0.088, 0.002)),
    ("Index2", 5, (0.003, 0.036, 0.0)),
    ("Index3", 6, (0.002, 0.025, 0.0)),
    # Middle
    ("Middle1", 1, (0.006, 0.094, 0.004)),
    ("Middle2", 8, (0.0, 0.041, 0.0)),
    ("Middle3", 9, (0.0, 0.028, 0.0)),
    # Ring
    ("Ring1", 1, (-0.014, 0.090, 0.002)),
    ("Ring2", 11, (-0.002, 0.037, 0.0)),
    ("Ring3", 12, (-0.001, 0.026, 0.0)),
    # Pinky
    ("Pinky1", 1, (-0.032, 0.080, -0.002)),
    ("Pinky2", 14, (-0.003, 0.029, 0.0)),
    ("Pinky3", 15, (-0.002, 0.020, 0.0)),
]


def compute_world_positions() -> list[np.ndarray]:
    world: list[np.ndarray] = []
    for _, parent, local_t in BONE_SPECS:
        lt = np.array(local_t, dtype=np.float32)
        if parent < 0:
            world.append(lt)
        else:
            world.append(world[parent] + lt)
    return world


def _normalize(v: np.ndarray) -> np.ndarray:
    n = float(np.linalg.norm(v))
    return v / n if n > 1e-7 else np.array([0.0, 1.0, 0.0], dtype=np.float32)


def add_sculpted_palm_and_cuff(
    verts: list[list[float]],
    joints: list[list[int]],
    weights: list[list[float]],
    indices: list[int],
    world_pos: list[np.ndarray],
) -> None:
    """Build a continuous lofted mesh from Forearm -> Wrist -> Palm -> Knuckle Ridge."""
    rings = 14
    seg = 24
    start_idx = len(verts)

    # Profile slices (t in 0..1 from forearm bottom to metacarpal knuckles)
    for r in range(rings):
        t = r / (rings - 1)
        if t < 0.28:
            # Forearm & wrist transition (y: -0.055 .. +0.008)
            u = t / 0.28
            y = -0.055 + u * 0.063
            rx = 0.026 - 0.002 * math.sin(u * math.pi)
            rz = 0.017 - 0.001 * math.sin(u * math.pi)
            cx = 0.0
            cz = 0.0
            thenar_bulge = 0.0
        else:
            # Palm flare towards knuckles (y: +0.008 .. +0.094)
            u = (t - 0.28) / 0.72
            y = 0.008 + u * 0.086
            rx = 0.026 + 0.017 * math.sin(min(1.0, u * 1.1) * math.pi * 0.62)
            rz = 0.0155 * (1.0 - 0.24 * (u ** 1.3))
            cx = -0.001 * u
            cz = 0.002 * math.sin(u * math.pi)
            thenar_bulge = 0.010 * math.sin(u * math.pi)

        # Skin blend between Forearm (0) and Wrist (1) near wrist line
        if t < 0.30:
            w_wrist = min(1.0, max(0.0, (t - 0.08) / 0.22))
            w_fore = 1.0 - w_wrist
            j_tuple = [0, 1, 0, 0]
            w_tuple = [w_fore, w_wrist, 0.0, 0.0]
        else:
            j_tuple = [1, 0, 0, 0]
            w_tuple = [1.0, 0.0, 0.0, 0.0]

        for s in range(seg):
            ang = 2.0 * math.pi * s / seg
            ca = math.cos(ang)
            sa = math.sin(ang)

            # Rectangularized rounded cross-section for natural human palm silhouette
            sq_ca = math.copysign(abs(ca) ** 0.82, ca)
            sq_sa = math.copysign(abs(sa) ** 0.88, sa)

            x = cx + rx * sq_ca
            z = cz + rz * sq_sa

            # Sculpt thumb-base thenar pad on +X, +Z (palm front)
            local_w = list(w_tuple)
            local_j = list(j_tuple)
            if t > 0.30 and ca > 0.2:
                extra = thenar_bulge * (ca ** 1.4) * (1.0 if sa >= 0 else 0.3)
                x += extra * 0.85
                z += extra * 0.45 * max(0.0, sa + 0.3)
                if t < 0.68 and ca > 0.55:
                    blend_t1 = 0.32 * math.sin(((t - 0.30) / 0.38) * math.pi)
                    local_j = [1, 2, 0, 0]
                    local_w = [1.0 - blend_t1, blend_t1, 0.0, 0.0]

            # Subtle dorsal knuckle dome & palmar hollowing
            if t > 0.45 and sa < -0.2:
                z += 0.0025 * math.sin(((t - 0.45) / 0.55) * math.pi) * (0.5 + 0.5 * math.cos(ang * 4))

            verts.append([float(x), float(y), float(z)])
            joints.append(local_j)
            weights.append(local_w)

    # Bottom cap center (Forearm base) & top cap center (Knuckle bridge)
    bot_center_idx = len(verts)
    verts.append([0.0, -0.055, 0.0])
    joints.append([0, 0, 0, 0])
    weights.append([1.0, 0.0, 0.0, 0.0])

    top_center_idx = len(verts)
    verts.append([-0.001, 0.094, 0.0])
    joints.append([1, 0, 0, 0])
    weights.append([1.0, 0.0, 0.0, 0.0])

    for r in range(rings - 1):
        for s in range(seg):
            ns = (s + 1) % seg
            a = start_idx + r * seg + s
            b = start_idx + r * seg + ns
            c = start_idx + (r + 1) * seg + s
            d = start_idx + (r + 1) * seg + ns
            indices.extend([a, b, d, a, d, c])

    for s in range(seg):
        ns = (s + 1) % seg
        a = start_idx + s
        b = start_idx + ns
        indices.extend([bot_center_idx, b, a])

        top_base = start_idx + (rings - 1) * seg
        ta = top_base + s
        tb = top_base + ns
        indices.extend([top_center_idx, ta, tb])


def add_articulated_finger(
    verts: list[list[float]],
    joints: list[list[int]],
    weights: list[list[float]],
    indices: list[int],
    world_pos: list[np.ndarray],
    bone_ids: tuple[int, int, int],
    parent_bone: int,
    tip_offset: tuple[float, float, float],
    radii: tuple[float, float, float, float],
) -> None:
    """Create a 3-phalanx finger mesh cleanly skinned across parent + 3 bone joints."""
    p0 = world_pos[bone_ids[0]]
    p1 = world_pos[bone_ids[1]]
    p2 = world_pos[bone_ids[2]]
    p3 = p2 + np.array(tip_offset, dtype=np.float32)

    pts = [p0, p1, p2, p3]
    rads = list(radii)
    rings_per_seg = 5
    seg = 16
    start_idx = len(verts)

    # Sample centerline smoothly from slight base overlap (-0.15) to tip cap (3.0)
    samples = []
    # Extend base slightly into palm/thumb web for seamless anatomical blending
    dir01 = _normalize(p1 - p0)
    p_root = p0 - dir01 * 0.008
    samples.append((p_root, rads[0] * 1.12, parent_bone, bone_ids[0], 0.72, 0.28))

    for phalanx in range(3):
        a = pts[phalanx]
        b = pts[phalanx + 1]
        ra = rads[phalanx]
        rb = rads[phalanx + 1]
        curr_bone = bone_ids[phalanx]
        prev_bone = parent_bone if phalanx == 0 else bone_ids[phalanx - 1]
        next_bone = bone_ids[phalanx + 1] if phalanx < 2 else curr_bone

        for k in range(rings_per_seg):
            u = k / rings_per_seg
            pos = a * (1.0 - u) + b * u
            # Gentle knuckle pad swelling right at joint boundaries (u near 0)
            knuckle_bump = 1.0 + 0.08 * math.exp(-((u - 0.05) ** 2) / 0.025)
            # Rounded taper into distal tip on last phalanx
            if phalanx == 2 and u > 0.65:
                tip_u = (u - 0.65) / 0.35
                rad = (ra * (1.0 - u) + rb * u) * math.cos(tip_u * math.pi * 0.42)
            else:
                rad = (ra * (1.0 - u) + rb * u) * knuckle_bump

            # Smooth Linear Blend Skinning across MCP / PIP / DIP joints
            if u < 0.20:
                blend = 0.50 + 2.5 * u  # 0.50 -> 1.00 on curr_bone
                samples.append((pos, rad, curr_bone, prev_bone, blend, 1.0 - blend))
            elif phalanx < 2 and u > 0.80:
                blend = 0.50 + 2.5 * (1.0 - u)  # 1.00 -> 0.50 on curr_bone
                samples.append((pos, rad, curr_bone, next_bone, blend, 1.0 - blend))
            else:
                samples.append((pos, rad, curr_bone, curr_bone, 1.0, 0.0))

    # Build rings with orthonormal frames along finger axis
    prev_axis = _normalize(p1 - p0)
    up_ref = np.array([0.0, 0.0, 1.0], dtype=np.float32)

    for idx_s, (center, rad, b_main, b_sec, w_main, w_sec) in enumerate(samples):
        if idx_s + 1 < len(samples):
            axis = _normalize(samples[idx_s + 1][0] - center)
        else:
            axis = prev_axis
        prev_axis = axis

        tangent = _normalize(np.cross(up_ref, axis))
        if np.linalg.norm(tangent) < 1e-4:
            tangent = _normalize(np.cross(np.array([1.0, 0.0, 0.0], dtype=np.float32), axis))
        normal = _normalize(np.cross(axis, tangent))

        for s in range(seg):
            ang = 2.0 * math.pi * s / seg
            # Subtle palmar pad flatness & dorsal finger breadth
            dx = math.cos(ang) * rad * 1.04
            dz = math.sin(ang) * rad * 0.90
            v = center + tangent * dx + normal * dz
            verts.append([float(v[0]), float(v[1]), float(v[2])])
            joints.append([int(b_main), int(b_sec), 0, 0])
            weights.append([float(w_main), float(w_sec), 0.0, 0.0])

    # Cap base & rounded fingertip dome
    root_center_idx = len(verts)
    verts.append([float(p_root[0]), float(p_root[1]), float(p_root[2])])
    joints.append([int(parent_bone), 0, 0, 0])
    weights.append([1.0, 0.0, 0.0, 0.0])

    tip_center_idx = len(verts)
    verts.append([float(p3[0]), float(p3[1]), float(p3[2])])
    joints.append([int(bone_ids[2]), 0, 0, 0])
    weights.append([1.0, 0.0, 0.0, 0.0])

    n_rings = len(samples)
    for r in range(n_rings - 1):
        for s in range(seg):
            ns = (s + 1) % seg
            a = start_idx + r * seg + s
            b = start_idx + r * seg + ns
            c = start_idx + (r + 1) * seg + s
            d = start_idx + (r + 1) * seg + ns
            indices.extend([a, b, d, a, d, c])

    for s in range(seg):
        ns = (s + 1) % seg
        indices.extend([root_center_idx, start_idx + ns, start_idx + s])
        last_base = start_idx + (n_rings - 1) * seg
        indices.extend([tip_center_idx, last_base + s, last_base + ns])


def compute_smooth_normals(verts: np.ndarray, indices: np.ndarray) -> np.ndarray:
    normals = np.zeros_like(verts, dtype=np.float32)
    tris = indices.reshape(-1, 3)
    v0 = verts[tris[:, 0]]
    v1 = verts[tris[:, 1]]
    v2 = verts[tris[:, 2]]
    face_normals = np.cross(v1 - v0, v2 - v0)
    np.add.at(normals, tris[:, 0], face_normals)
    np.add.at(normals, tris[:, 1], face_normals)
    np.add.at(normals, tris[:, 2], face_normals)
    norms = np.linalg.norm(normals, axis=1, keepdims=True)
    norms = np.where(norms < 1e-7, 1.0, norms)
    return (normals / norms).astype(np.float32)


def _pad4(data: bytes, fill: bytes = b"\x00") -> bytes:
    rem = len(data) % 4
    if rem == 0:
        return data
    return data + fill * (4 - rem)


def export_glb(out_path: Path) -> None:
    world_pos = compute_world_positions()
    verts: list[list[float]] = []
    joints: list[list[int]] = []
    weights: list[list[float]] = []
    indices: list[int] = []

    add_sculpted_palm_and_cuff(verts, joints, weights, indices, world_pos)

    # Thumb: slightly diagonal upward orientation matching human thumb
    add_articulated_finger(
        verts, joints, weights, indices, world_pos,
        bone_ids=(2, 3, 4), parent_bone=1,
        tip_offset=(0.011, 0.016, 0.002),
        radii=(0.0135, 0.0110, 0.0095, 0.0080),
    )
    # Index
    add_articulated_finger(
        verts, joints, weights, indices, world_pos,
        bone_ids=(5, 6, 7), parent_bone=1,
        tip_offset=(0.001, 0.020, 0.0),
        radii=(0.0096, 0.0086, 0.0076, 0.0064),
    )
    # Middle
    add_articulated_finger(
        verts, joints, weights, indices, world_pos,
        bone_ids=(8, 9, 10), parent_bone=1,
        tip_offset=(0.0, 0.022, 0.0),
        radii=(0.0098, 0.0088, 0.0078, 0.0065),
    )
    # Ring
    add_articulated_finger(
        verts, joints, weights, indices, world_pos,
        bone_ids=(11, 12, 13), parent_bone=1,
        tip_offset=(-0.001, 0.020, 0.0),
        radii=(0.0092, 0.0082, 0.0072, 0.0060),
    )
    # Pinky
    add_articulated_finger(
        verts, joints, weights, indices, world_pos,
        bone_ids=(14, 15, 16), parent_bone=1,
        tip_offset=(-0.001, 0.016, 0.0),
        radii=(0.0080, 0.0070, 0.0062, 0.0052),
    )

    v_arr = np.array(verts, dtype=np.float32)
    j_arr = np.array(joints, dtype=np.uint8)
    w_arr = np.array(weights, dtype=np.float32)
    i_arr = np.array(indices, dtype=np.uint16)
    n_arr = compute_smooth_normals(v_arr, i_arr)

    # Re-normalize skin weights strictly to sum == 1.0
    w_sum = np.sum(w_arr, axis=1, keepdims=True)
    w_sum = np.where(w_sum < 1e-6, 1.0, w_sum)
    w_arr = (w_arr / w_sum).astype(np.float32)

    # Inverse bind matrices: 17 x mat4 column-major (translate by -world_pos[j])
    ibm = np.zeros((len(BONE_SPECS), 16), dtype=np.float32)
    for j_idx, wp in enumerate(world_pos):
        mat = np.eye(4, dtype=np.float32)
        mat[0, 3] = -wp[0]
        mat[1, 3] = -wp[1]
        mat[2, 3] = -wp[2]
        # glTF expects column-major order
        ibm[j_idx] = mat.T.reshape(-1)

    # Pack BIN buffer with 4-byte aligned offsets
    bin_chunks: list[bytes] = []
    buffer_views: list[dict] = []

    def push_view(raw_bytes: bytes, target: int | None = None) -> tuple[int, int]:
        offset = sum(len(c) for c in bin_chunks)
        padded = _pad4(raw_bytes, b"\x00")
        bin_chunks.append(padded)
        bv: dict = {
            "buffer": 0,
            "byteOffset": offset,
            "byteLength": len(raw_bytes),
        }
        if target is not None:
            bv["target"] = target
        idx = len(buffer_views)
        buffer_views.append(bv)
        return idx, len(raw_bytes)

    bv_pos, _ = push_view(v_arr.tobytes(), target=34962)
    bv_norm, _ = push_view(n_arr.tobytes(), target=34962)
    bv_joints, _ = push_view(j_arr.tobytes(), target=34962)
    bv_weights, _ = push_view(w_arr.tobytes(), target=34962)
    bv_idx, _ = push_view(i_arr.tobytes(), target=34963)
    bv_ibm, _ = push_view(ibm.tobytes(), target=None)

    bin_bytes = b"".join(bin_chunks)

    v_min = v_arr.min(axis=0).tolist()
    v_max = v_arr.max(axis=0).tolist()
    v_count = len(v_arr)
    i_count = len(i_arr)

    accessors = [
        {
            "bufferView": bv_pos,
            "componentType": 5126,
            "count": v_count,
            "type": "VEC3",
            "min": [float(x) for x in v_min],
            "max": [float(x) for x in v_max],
        },
        {
            "bufferView": bv_norm,
            "componentType": 5126,
            "count": v_count,
            "type": "VEC3",
        },
        {
            "bufferView": bv_joints,
            "componentType": 5121,
            "count": v_count,
            "type": "VEC4",
        },
        {
            "bufferView": bv_weights,
            "componentType": 5126,
            "count": v_count,
            "type": "VEC4",
        },
        {
            "bufferView": bv_idx,
            "componentType": 5123,
            "count": i_count,
            "type": "SCALAR",
        },
        {
            "bufferView": bv_ibm,
            "componentType": 5126,
            "count": len(BONE_SPECS),
            "type": "MAT4",
        },
    ]

    # Nodes: 0..16 are skeleton joints, 17 is SkinnedMesh node, 18 is ArmatureRoot
    children_map: dict[int, list[int]] = {i: [] for i in range(len(BONE_SPECS))}
    for j_idx, (_, parent, _) in enumerate(BONE_SPECS):
        if parent >= 0:
            children_map[parent].append(j_idx)

    nodes: list[dict] = []
    for j_idx, (name, _, local_t) in enumerate(BONE_SPECS):
        node: dict = {
            "name": name,
            "translation": [float(local_t[0]), float(local_t[1]), float(local_t[2])],
        }
        if children_map[j_idx]:
            node["children"] = children_map[j_idx]
        nodes.append(node)

    mesh_node_idx = len(nodes)
    nodes.append({
        "name": "IsyaraHandMesh",
        "mesh": 0,
        "skin": 0,
    })

    root_node_idx = len(nodes)
    nodes.append({
        "name": "ArmatureRoot",
        "children": [0, mesh_node_idx],
    })

    gltf = {
        "asset": {
            "version": "2.0",
            "generator": "Isyara Procedural Rigged Hand Builder",
        },
        "scene": 0,
        "scenes": [{"nodes": [root_node_idx]}],
        "nodes": nodes,
        "skins": [
            {
                "name": "HandSkeleton",
                "inverseBindMatrices": 5,
                "skeleton": 0,
                "joints": list(range(len(BONE_SPECS))),
            }
        ],
        "materials": [
            {
                "name": "IsyaraHandMaterial",
                "pbrMetallicRoughness": {
                    "baseColorFactor": [0.95, 0.78, 0.66, 1.0],
                    "metallicFactor": 0.04,
                    "roughnessFactor": 0.58,
                },
                "doubleSided": True,
            }
        ],
        "meshes": [
            {
                "name": "HandMesh",
                "primitives": [
                    {
                        "attributes": {
                            "POSITION": 0,
                            "NORMAL": 1,
                            "JOINTS_0": 2,
                            "WEIGHTS_0": 3,
                        },
                        "indices": 4,
                        "material": 0,
                    }
                ],
            }
        ],
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_bytes)}],
    }

    json_bytes = _pad4(
        json.dumps(gltf, separators=(",", ":")).encode("utf-8"),
        b"\x20",
    )

    total_length = 12 + 8 + len(json_bytes) + 8 + len(bin_bytes)
    header = struct.pack("<III", 0x46546C67, 2, total_length)
    json_chunk = struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
    bin_chunk = struct.pack("<II", len(bin_bytes), 0x004E4942) + bin_bytes

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(header + json_chunk + bin_chunk)
    print(
        f"[GLB] Wrote {out_path} ({total_length:,} bytes) | "
        f"verts={v_count}, tris={i_count // 3}, joints={len(BONE_SPECS)}"
    )


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    export_glb(root / "isyara_app" / "assets" / "3d" / "isyara_hand_rigged.glb")
