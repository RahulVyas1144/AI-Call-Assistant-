# ai_call_assistant

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Backend Proxy Setup

This project now includes a secure backend proxy to keep your OpenAI API key out of the Flutter app.

1. Copy `backend/.env.example` to `backend/.env`.
2. Add your OpenAI API key to `backend/.env`.
3. Run `npm install` inside the `backend` folder.
4. Start the backend with `npm start`.
5. Run the Flutter app with the backend enabled:

```bash
flutter run --dart-define=BACKEND_URL=http://localhost:3000
```

If you use an Android emulator, use `http://10.0.2.2:3000` instead of `localhost`.
### Twilio Real-Call AI Assistant Setup

This app now supports a real phone-number AI assistant using Twilio voice webhooks.

1. Buy or configure a Twilio phone number in your Twilio console.
2. Set the phone number's Voice webhook to your backend's `/voice` endpoint.
   - Example: `https://your-backend.example.com/voice`
3. If running locally, expose the backend with a tunnel such as `ngrok`.
4. In the app, login with your phone number and open Settings.
5. Tap `Linked Twilio Number` and enter the Twilio phone number you want to route through the AI assistant.
6. Twilio calls to that linked number will be answered by the AI assistant.

#### How the call flow works

- Twilio sends incoming calls to `/voice`.
- The backend responds with TwiML and prompts the caller to speak.
- Twilio sends the caller's speech to `/gather`.
- The backend forwards the speech to OpenAI, receives an AI reply, and returns TwiML to speak back to the caller.
- The call loops as long as the caller continues speaking.
