
import numpy as np
import mediapipe as mp


class HandDetector:

    def __init__(self, model_path, confidence=0.1):

        options = mp.tasks.vision.HandLandmarkerOptions(
            base_options=mp.tasks.BaseOptions(
                model_asset_path=model_path
            ),
            running_mode=mp.tasks.vision.RunningMode.IMAGE,
            num_hands=1,
            min_hand_detection_confidence=confidence,
            min_hand_presence_confidence=confidence
        )

        self.landmarker = (
            mp.tasks.vision.HandLandmarker.create_from_options(options)
        )

    def detect(self, image_rgb):

        mp_image = mp.Image(
            image_format=mp.ImageFormat.SRGB,
            data=np.ascontiguousarray(image_rgb)
        )

        result = self.landmarker.detect(mp_image)

        if not result.hand_landmarks:
            return None, None

        landmarks = np.array(
            [
                [p.x, p.y, p.z]
                for p in result.hand_landmarks[0]
            ],
            dtype=np.float32
        )

        handedness = result.handedness[0][0].category_name

        return landmarks, handedness

    def close(self):
        self.landmarker.close()
