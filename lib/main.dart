import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:shared_preferences/shared_preferences.dart';

const String backendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'http://localhost:3000',
);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyApp());
}

// ---------------- MODEL ----------------
class CallModel {
  final String name;
  final String time;
  final String status;

  CallModel({required this.name, required this.time, required this.status});
}

// ---------------- APP ROOT ----------------
class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Call Assistant',
      home: LoginScreen(),
    );
  }
}


class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool isOn = true;
  int _currentIndex = 0;

  final List<Widget> _pages = [
    HomeContent(),
    CallLogsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.call),
            label: 'Calls',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class HomeContent extends StatefulWidget {
  @override
  _HomeContentState createState() => _HomeContentState();
}

class _HomeContentState extends State<HomeContent> {
  bool isOn = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E3C72), Color(0xFF2A5298)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          SizedBox(height: 40),

          Text(
            "AI Call Assistant",
            style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold),
          ),

          Text("Manage your calls with AI",
              style: TextStyle(color: Colors.white70)),

          SizedBox(height: 30),

          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("AI Assistant",
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    Switch(
                      value: isOn,
                      onChanged: (v) => setState(() => isOn = v),
                    ),
                  ],
                ),
                SizedBox(height: 10),
                Text(isOn ? "🟢 AI Active" : "🔴 AI Off"),
              ],
            ),
          ),

          SizedBox(height: 20),

          Row(
            children: [
              Expanded(child: buildCard("Handled", "5", Icons.call)),
              SizedBox(width: 10),
              Expanded(child: buildCard("Missed", "2", Icons.call_missed)),
            ],
          ),

          SizedBox(height: 20),

          Text("Recent Activity",
              style: TextStyle(color: Colors.white, fontSize: 18)),

          SizedBox(height: 10),

          buildActivity("AI handled a call"),
          buildActivity("Missed call from unknown"),
        ],
      ),
    );
  }

  Widget buildCard(String title, String value, IconData icon) {
    return Container(
      padding: EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.blue),
          SizedBox(height: 10),
          Text(value, style: TextStyle(fontSize: 18)),
          Text(title),
        ],
      ),
    );
  }

  Widget buildActivity(String text) {
    return Container(
      margin: EdgeInsets.symmetric(vertical: 5),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white24,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: TextStyle(color: Colors.white)),
    );
  }
}

// ---------------- CALL LOGS ----------------
class CallLogsScreen extends StatelessWidget {
  final List<CallModel> calls = [
    CallModel(name: "Ananya", time: "10:15 AM", status: "AI"),
    CallModel(name: "+91 9876543210", time: "9:45 AM", status: "Missed"),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Call Logs")),
      body: ListView.builder(
        itemCount: calls.length,
        itemBuilder: (context, index) {
          return ListTile(
            leading: CircleAvatar(child: Icon(Icons.person)),
            title: Text(calls[index].name),
            subtitle: Text(calls[index].time),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(calls[index].status),
                Text("0:45", style: TextStyle(fontSize: 12)),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ChatScreen()),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------- SETTINGS ----------------
class SettingsScreen extends StatefulWidget {
  @override
  _SettingsScreenState createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool isLoggingOut = false;
  bool isRegisteringNumber = false;
  String linkedTwilioNumber = '';

  @override
  void initState() {
    super.initState();
    _loadTwilioNumber();
  }

  Future<void> _loadTwilioNumber() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      linkedTwilioNumber = prefs.getString('twilioNumber') ?? '';
    });
  }

  Future<void> _registerTwilioNumber() async {
    final controller = TextEditingController(text: linkedTwilioNumber);
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<String?>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Link Twilio Number'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              decoration: InputDecoration(hintText: '+1234567890'),
              keyboardType: TextInputType.phone,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your Twilio number.';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(context, controller.text.trim());
                }
              },
              child: Text('Save'),
            ),
          ],
        );
      },
    );

    if (result == null) return;

    setState(() {
      isRegisteringNumber = true;
    });

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('authToken');

    if (token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please login again before linking a number.')),
      );
      setState(() {
        isRegisteringNumber = false;
      });
      return;
    }

    try {
      final response = await http.post(
        Uri.parse('$backendUrl/register-number'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'twilioNumber': result}),
      );

      if (response.statusCode != 200) {
        final error = jsonDecode(response.body)['error'] ?? 'Registration failed.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      } else {
        await prefs.setString('twilioNumber', result);
        setState(() {
          linkedTwilioNumber = result;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Twilio number linked successfully.')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Network error: ${e.toString()}')));
    } finally {
      setState(() {
        isRegisteringNumber = false;
      });
    }
  }

  Future<void> _logout() async {
    setState(() {
      isLoggingOut = true;
    });

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('authToken');

    if (token != null) {
      try {
        await http.post(
          Uri.parse('$backendUrl/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        );
      } catch (_) {
        // ignore network errors during logout
      }
    }

    await prefs.remove('authToken');
    await prefs.remove('phone');

    setState(() {
      isLoggingOut = false;
    });

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Settings")),
      body: ListView(
        children: [
          ListTile(title: Text("Assistant Name"), trailing: Text("Priya")),
          ListTile(title: Text("Language"), trailing: Text("Auto")),
          ListTile(
            title: Text("Linked Twilio Number"),
            subtitle: Text(linkedTwilioNumber.isEmpty ? 'Not linked' : linkedTwilioNumber),
            trailing: isRegisteringNumber ? CircularProgressIndicator() : Icon(Icons.link),
            onTap: isRegisteringNumber ? null : _registerTwilioNumber,
          ),
          Divider(),
          ListTile(
            title: Text("Logout"),
            subtitle: Text("Sign out and clear the session token."),
            trailing: isLoggingOut ? CircularProgressIndicator() : Icon(Icons.exit_to_app),
            onTap: isLoggingOut ? null : _logout,
          ),
        ],
      ),
    );
  }
}

// ---------------- CHAT SCREEN ----------------
class ChatScreen extends StatefulWidget {
  @override
  _ChatScreenState createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController controller = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final FlutterTts tts = FlutterTts();
  late stt.SpeechToText speech;

  bool isListening = false;
  bool isSending = false;
  String recognitionStatus = "Tap the mic and speak";

  List<Map<String, String>> messages = [
    {
      "sender": "ai",
      "text": "Hello! I'm Priya, your voice assistant. Tap the mic to speak and then press send."
    }
  ];

  List<Map<String, String>> chatHistory = [
    {
      "role": "system",
      "content": "You are Priya, Rahul's assistant. Respond in a helpful and polite way."
    }
  ];

  @override
  void initState() {
    super.initState();
    speech = stt.SpeechToText();
  }

  @override
  void dispose() {
    controller.dispose();
    scrollController.dispose();
    tts.stop();
    super.dispose();
  }

  Future<bool> requestMicPermission() async {
    PermissionStatus status = await Permission.microphone.status;
    if (status.isGranted) return true;

    status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> speak(String text) async {
    await tts.setLanguage("en-US");
    await tts.setPitch(1.0);
    await tts.setSpeechRate(0.95);
    await tts.speak(text);
  }

  Future<void> listen() async {
    if (!isListening) {
      bool granted = await requestMicPermission();
      if (!granted) {
        setState(() {
          recognitionStatus = "Microphone permission required.";
        });
        return;
      }

      bool available = await speech.initialize(
        onError: (error) {
          setState(() {
            recognitionStatus = "Speech error: ${error.errorMsg}";
          });
        },
        onStatus: (status) {
          setState(() {
            recognitionStatus = status;
          });
        },
      );

      if (!available) {
        setState(() {
          recognitionStatus = "Speech recognition unavailable.";
        });
        return;
      }

      setState(() {
        isListening = true;
        recognitionStatus = "Listening...";
      });

      speech.listen(
        onResult: (result) {
          setState(() {
            controller.text = result.recognizedWords;
            recognitionStatus = result.finalResult ? "Tap send to ask the assistant" : "Listening...";
          });
        },
      );
    } else {
      speech.stop();
      setState(() {
        isListening = false;
        recognitionStatus = "Tap the mic and speak";
      });
    }
  }

  Future<String?> _getAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('authToken');
  }

  Future<String> getAIResponse(String message) async {
    final authToken = await _getAuthToken();
    if (authToken == null || authToken.isEmpty) {
      return 'Authentication token is missing. Please login again.';
    }

    chatHistory.add({"role": "user", "content": message});

    final response = await http.post(
      Uri.parse('$backendUrl/chat'),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $authToken",
      },
      body: jsonEncode({
        "messages": chatHistory,
      }),
    );

    if (response.statusCode != 200) {
      final errorBody = jsonDecode(response.body);
      final errorMessage = errorBody['error'] ??
          'AI service error: ${response.statusCode}. Please check your backend setup.';
      return 'Error: $errorMessage';
    }

    final data = jsonDecode(response.body);
    final aiReply = data["reply"] as String? ??
        "I couldn't understand the response from the AI service.";

    chatHistory.add({"role": "assistant", "content": aiReply});
    return aiReply;
  }

  Future<void> sendMessage() async {
    final userText = controller.text.trim();
    if (userText.isEmpty || isSending) return;

    setState(() {
      messages.add({"sender": "user", "text": userText});
      messages.add({"sender": "ai", "text": "Thinking..."});
      controller.clear();
      isSending = true;
    });

    await _scrollToBottom();
    final aiReply = await getAIResponse(userText);
    await speak(aiReply);

    setState(() {
      messages.removeLast();
      messages.add({"sender": "ai", "text": aiReply});
      isSending = false;
      recognitionStatus = "Tap the mic and speak";
    });

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("AI Voice Assistant")),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: EdgeInsets.all(10),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                final isAI = msg["sender"] == "ai";
                return Align(
                  alignment: isAI ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: EdgeInsets.symmetric(vertical: 5),
                    padding: EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isAI ? Colors.blue : Colors.grey[300],
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      msg["text"] ?? "",
                      style: TextStyle(color: isAI ? Colors.white : Colors.black87),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            color: Colors.grey[100],
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        decoration: InputDecoration(
                          hintText: "Type or speak your question...",
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    IconButton(
                      icon: Icon(isListening ? Icons.mic : Icons.mic_none),
                      color: isListening ? Colors.red : Colors.black,
                      onPressed: listen,
                    ),
                    IconButton(
                      icon: Icon(Icons.send, color: Colors.blue),
                      onPressed: sendMessage,
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: Colors.grey[700]),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        recognitionStatus,
                        style: TextStyle(color: Colors.grey[700], fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- AUDIO PLAYER ----------------
class AudioPlayerScreen extends StatefulWidget {
  @override
  _AudioPlayerScreenState createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  final player = AudioPlayer();
  bool isPlaying = false;

  void playAudio() async {
    await player.play(UrlSource(
        "https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3"));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Recording")),
      body: Center(
        child: IconButton(
          iconSize: 80,
          icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
          onPressed: () {
            setState(() => isPlaying = !isPlaying);
            playAudio();
          },
        ),
      ),
    );
  }
}






// ONLY showing FIXED LOGIN PART (rest of your code is already correct)

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController phoneController = TextEditingController();
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  Future<void> _checkExistingSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('authToken');
    if (token != null && token.isNotEmpty) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen()),
      );
    }
  }

  Future<void> login() async {
    final phone = phoneController.text.trim();
    if (phone.isEmpty) return;

    setState(() => isLoading = true);

    try {
      final response = await http.post(
        Uri.parse('$backendUrl/login'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"phone": phone}),
      );

      if (response.statusCode != 200) {
        final error = jsonDecode(response.body)['error'] ?? 'Login failed';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
      } else {
        final data = jsonDecode(response.body);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('phone', data['phone']);
        await prefs.setString('authToken', data['token']);

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => HomeScreen()),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login error: ${e.toString()}')),
      );
    } finally {
      setState(() => isLoading = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F2027), Color(0xFF2C5364)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [

                Icon(Icons.smart_toy, size: 80, color: Colors.white),

                SizedBox(height: 20),

                Text(
                  "AI Call Assistant",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold),
                ),

                SizedBox(height: 10),

                Text(
                  "Enter your phone number",
                  style: TextStyle(color: Colors.white70),
                ),

                SizedBox(height: 30),

                Container(
  padding: EdgeInsets.symmetric(horizontal: 10),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Row(
    children: [

      Icon(Icons.phone, color: Colors.grey),

      SizedBox(width: 10),

      Expanded(
        child: TextField(
          controller: phoneController,
          keyboardType: TextInputType.number,
          maxLength: 10,
          decoration: InputDecoration(
            hintText: "Enter 10-digit mobile number",
            border: InputBorder.none,
            counterText: "", // removes counter
          ),
        ),
      ),
    ],
  ),
),

                SizedBox(height: 15),



                SizedBox(height: 20),

              ElevatedButton(
  style: ElevatedButton.styleFrom(
    backgroundColor: Colors.black,
    padding: EdgeInsets.symmetric(horizontal: 80, vertical: 15),
  ),
  onPressed: login,
  child: Text("Continue"),
),
              ],
            ),
          ),
        ),
      ),
    );
  }
}