# ऐप चालू करने के तरीके

1. Flutter और Android Studio इंस्टॉल करें, फिर चलाएं:
   `flutter create quiz_app && cd quiz_app`
   `flutter pub add firebase_core firebase_auth cloud_firestore firebase_ai http`
2. console.firebase.google.com पर प्रोजेक्ट बनाएं:
   - Authentication में Phone चालू करें (असली SMS के लिए Blaze यानी पेड प्लान लगता है; जाँच के लिए test number जोड़ सकते हैं)।
   - Firestore Database बनाएं और Rules में `firestore.rules` पेस्ट करें।
   - AI Logic में Gemini Developer API चालू करें।
3. `dart pub global activate flutterfire_cli` और `flutterfire configure` चलाएं।
4. Android ऐप की SHA-1 और SHA-256 Firebase में जोड़ें (OTP के लिए ज़रूरी)।
5. `lib/main.dart` को दी गई फ़ाइल से बदलें। दोनों मैनेजर के नंबर `main.dart` और rules, दोनों में बदलें।
6. `android/app/src/main/AndroidManifest.xml` में जोड़ें:
   `<uses-permission android:name="android.permission.INTERNET"/>`
7. `flutter run` से जाँचें, `flutter build apk --release` से APK बनाएं।
