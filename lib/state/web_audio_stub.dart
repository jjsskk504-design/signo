/// Phone and desktop apps play sound through the audio and speech plugins;
/// these web-only paths do nothing there.
void webUnlockAudio() {}

bool webPlaySwipe(bool known) => false;

bool webPlayAsset(String asset, double rate) => false;

bool webSpeak(String text, double rate) => false;

bool webHasKoreanVoice() => true;
