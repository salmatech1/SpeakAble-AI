# Credits
ASL fingerspelling images (asl) come from the npm package
handsign-multilingual 0.5.0, whose images are from
https://github.com/syauqy/handsign-tensorflow.
Changes: converted from SVG to PNG and recoloured dark blue.

## License
BSD-2-Clause (BSD-2)

Copyright (c) 2024 Antonio Mudarra Machuca (nonodev96@gmail.com)
Copyright (c) 2021 Syauqy Nurul Aziz (American Sign Language descriptions and images, from https://github.com/syauqy/handsign-tensorflow)

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.


# three.js
three-hands.js is three.js r159 (https://threejs.org) with its GLTFLoader, bundled
with esbuild. MIT License, Copyright 2010-2023 Three.js Authors.

# 3D hands
models/hands/left.glb and right.glb: "generic-hand" models of the WebXR Input
Profiles (npm @webxr-input-profiles/assets). MIT License, Copyright (c) 2019 Amazon.
See models/hands/LICENSE.md. Used without changes; the skin material is set in avatar.js.

# MediaPipe
vendor/mediapipe (npm @mediapipe/tasks-vision 1.4.0) and models/hand_landmarker.task:
Google MediaPipe, Apache License 2.0. See vendor/mediapipe/LICENSE and NOTICE.

# Letter model
models/lettres_svm.json: Salma's SVM letter model (SpeakAble AI, asl_module),
converted from her .pkl file by outils/exporter_lettres.py.
