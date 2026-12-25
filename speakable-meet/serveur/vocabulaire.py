"""SpeakAble meeting vocabulary.

Keys are the sign names of the Kaggle "Google - Isolated Sign Language
Recognition" dataset (asl-signs). Values are the English text shown when the
sign is recognized, and the spoken words that the avatar signs with it.
"""
VOCABULARY = {
    "hello":       {"text": "Hello",       "words": ["hello", "hi", "hey"]},
    "bye":         {"text": "Bye",         "words": ["bye", "goodbye"]},
    "thankyou":    {"text": "Thank you",   "words": ["thank you", "thanks"]},
    "please":      {"text": "Please",      "words": ["please"]},
    "yes":         {"text": "Yes",         "words": ["yes", "yeah", "yep"]},
    "no":          {"text": "No",          "words": ["no", "nope"]},
    "fine":        {"text": "Fine",        "words": ["fine", "ok", "okay", "good", "great"]},
    "finish":      {"text": "Finished",    "words": ["finish", "finished", "done"]},
    "wait":        {"text": "Wait",        "words": ["wait", "moment"]},
    "later":       {"text": "Later",       "words": ["later"]},
    "now":         {"text": "Now",         "words": ["now", "today"]},
    "tomorrow":    {"text": "Tomorrow",    "words": ["tomorrow"]},
    "time":        {"text": "Time",        "words": ["time", "when"]},
    "where":       {"text": "Where",       "words": ["where"]},
    "who":         {"text": "Who",         "words": ["who"]},
    "why":         {"text": "Why",         "words": ["why"]},
    "think":       {"text": "Think",       "words": ["think", "believe"]},
    "listen":      {"text": "Listen",      "words": ["listen", "hear"]},
    "talk":        {"text": "Talk",        "words": ["talk", "speak", "say"]},
    "see":         {"text": "See",         "words": ["see", "look", "watch"]},
    "same":        {"text": "Same",        "words": ["same", "too", "also"]},
    "callonphone": {"text": "Call",        "words": ["call", "phone"]},
    "you":         {"text": "You",         "words": ["you", "your"]},
    "weus":        {"text": "We",          "words": ["we", "us", "our"]},
}
