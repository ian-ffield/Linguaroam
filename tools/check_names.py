# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Finds capitalised names that a script uses but never declares (a missing const or class_name),
which Godot reports only when the script loads. Engine classes are listed in `builtin`.
Usage: python3 tools/check_names.py [project_root]"""
import re, glob, sys, os
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
files = glob.glob(root + "/**/*.gd", recursive=True)
autoloads = {"Log","Settings","Storage","Content","Learner","Clock","Progress","Voice","Sfx","Life"}
declared_global = set(autoloads)
texts = {}
for f in files:
    t = open(f, encoding="utf-8").read()
    texts[f] = t
    for m in re.finditer(r"^\s*class_name\s+([A-Z][A-Za-z0-9_]*)", t, re.M):
        declared_global.add(m.group(1))
# Godot 4 built-in classes and globals the game uses
builtin = set("""Vector2 Vector3 Vector2i Vector3i Color Rect2 Rect2i Transform2D Transform3D Basis Quaternion Plane AABB
Array Dictionary String StringName NodePath PackedByteArray PackedInt32Array PackedInt64Array PackedFloat32Array PackedFloat64Array
Marker3D AudioEffectBandPassFilter AudioEffectDistortion AudioEffectEQ6
PackedStringArray PackedVector2Array PackedVector3Array PackedColorArray MenuBar TextServer PhysicsRayQueryParameters3D PhysicsShapeQueryParameters3D PhysicsDirectSpaceState3D InputEventScreenTouch ConfirmationDialog HFlowContainer HTTPRequest HTTPClient SubViewportContainer BaseMaterial3D CylinderShape3D Variant PrimitiveMesh CollisionObject3D AudioEffectPitchShift AudioEffectRecord AudioStreamMicrophone ClassDB RegEx Callable Signal Object RefCounted Node Node2D Node3D Control
Label Button LineEdit TextEdit RichTextLabel Panel PanelContainer VBoxContainer HBoxContainer GridContainer ScrollContainer MarginContainer
CenterContainer Window AcceptDialog ColorRect TextureRect TextureProgressBar ProgressBar Timer Tween Label3D Sprite3D MeshInstance3D
MultiMeshInstance3D MultiMesh StaticBody3D CharacterBody3D CollisionShape3D CollisionPolygon3D ConvexPolygonShape3D BoxShape3D
CapsuleShape3D SphereShape3D WorldBoundaryShape3D HeightMapShape3D ConcavePolygonShape3D Camera3D DirectionalLight3D OmniLight3D SpotLight3D
WorldEnvironment Environment CameraAttributesPractical CameraAttributes ArrayMesh SurfaceTool MeshDataTool BoxMesh SphereMesh CylinderMesh
PrismMesh PlaneMesh QuadMesh CapsuleMesh TorusMesh TextMesh Mesh StandardMaterial3D ShaderMaterial Shader Material Texture2D Image
ImageTexture NoiseTexture2D FastNoiseLite Noise Font FontFile SystemFont Theme StyleBoxFlat StyleBoxEmpty StyleBoxLine StyleBoxTexture
AudioStreamPlayer AudioStreamPlayer3D AudioStreamWAV AudioStreamGenerator AudioStreamGeneratorPlayback AudioServer AudioStream
AudioStreamOggVorbis Input InputEvent InputEventKey InputEventMouseButton InputEventMouseMotion InputEventAction InputMap
FileAccess DirAccess JSON ConfigFile ResourceLoader ResourceSaver Resource DisplayServer RenderingServer Engine OS Time WorkerThreadPool ProjectSettings
Performance Thread Mutex Semaphore Random RandomNumberGenerator Dir Marshalls Geometry2D Geometry3D Curve Curve2D Path3D PathFollow3D
Area3D RayCast3D ShapeCast3D Viewport SubViewport Skeleton3D SceneTree PackedScene ViewportTexture SpinBox OptionButton CheckBox
CheckButton ButtonGroup MenuButton PopupMenu PopupPanel ItemList Tree TabContainer TabBar LinkButton BaseButton Slider HSlider VSlider HSeparator VSeparator
ScrollBar FoldableContainer Container BoxContainer FlowContainer AspectRatioContainer SplitContainer GraphNode Gradient GradientTexture1D
GradientTexture2D Control Node CanvasLayer CanvasItem Sprite2D AnimationPlayer AnimationTree Tween SceneTreeTimer Button TextureButton
Shader ShaderMaterial Environment Sky ProceduralSkyMaterial PanoramaSkyMaterial CanvasItemMaterial ParticleProcessMaterial GPUParticles3D
CPUParticles3D Decal OccluderInstance3D GeometryInstance3D VisualInstance3D PhysicsBody3D RigidBody3D Joint3D HingeJoint3D
MeshLibrary GridMap TileMap Polygon2D Line2D MultiMeshInstance2D Light2D PointLight2D DirectionalLight2D Camera2D Path2D CSGBox3D
CSGPolygon3D CSGMesh3D ColorPicker Popup Dictionary Vector4 Vector4i Projection AudioEffect Semaphore Callable Time Math Wait Key""".split())
problems = []
for f, t in texts.items():
    local = set(re.findall(r"^\s*(?:const|enum|class_name|class)\s+([A-Z][A-Za-z0-9_]*)", t, re.M))
    # strip strings and comments
    code = []
    for line in t.split("\n"):
        line = re.sub(r'"(?:[^"\\]|\\.)*"', '""', line)
        line = line.split("#")[0]
        line = re.sub(r"//.*", "", line)
        code.append(line)
    code = "\n".join(code)
    for m in re.finditer(r"(?<![\w.])([A-Z][A-Za-z0-9_]*)\b", code):
        name = m.group(1)
        if len(name) == 1 or (name.isupper() and len(name) > 1):
            # enum-style constants like MAX_SIZE
            continue
        if name in local or name in declared_global or name in builtin:
            continue
        line_no = code[:m.start()].count("\n") + 1
        problems.append((f.replace(root + "/", ""), line_no, name))
seen = set()
for p in problems:
    if (p[0], p[2]) in seen:
        continue
    seen.add((p[0], p[2]))
    print("%s:%d  %s" % p)
print("total unique (file, name):", len(seen))
sys.exit(1 if seen else 0)
