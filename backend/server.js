const express = require('express');
const cors = require('cors');
const dotenv = require('dotenv');
const crypto = require('crypto');
const path = require('path');
const fs = require('fs');
const database = require('./database');

dotenv.config();

const app = express();
const port = process.env.PORT || 3000;
const openAIKey = process.env.OPENAI_API_KEY;
const SESSION_LIFETIME_MS = 24 * 60 * 60 * 1000; // 24 hours
const sessions = new Map();
const twilioNumberToSessionToken = new Map();
const callConversations = new Map();
const mediaStreamSessions = new Map();

app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(express.static(path.join(__dirname, 'public')));

function isSessionExpired(session) {
  return Date.now() > session.expiresAt;
}

function cleanupExpiredSessions() {
  for (const [token, session] of sessions.entries()) {
    if (isSessionExpired(session)) {
      sessions.delete(token);
      if (session.twilioNumber) {
        twilioNumberToSessionToken.delete(session.twilioNumber);
      }
    }
  }
}

setInterval(cleanupExpiredSessions, 15 * 60 * 1000); // cleanup every 15 minutes

app.get('/admin/stats', async (req, res) => {
  try {
    const activeSessions = Array.from(sessions.values()).filter(s => !isSessionExpired(s));
    const linkedNumbers = Array.from(sessions.values()).filter(s => s.twilioNumber).length;

    const callStats = await database.getAllCallsStats();
    const totalCalls = callStats.reduce((sum, row) => sum + Number(row.count), 0);

    const recentCalls = await new Promise((resolve, reject) => {
      database.getDatabase().all(
        `SELECT callId, phone, callerId, timestamp, duration, summary FROM calls ORDER BY timestamp DESC LIMIT 20`,
        [],
        (err, rows) => {
          if (err) {
            reject(err);
          } else {
            resolve(rows || []);
          }
        }
      );
    });

    return res.json({
      activeSessions: activeSessions.length,
      linkedNumbers,
      totalCalls,
      sessions: activeSessions.map(s => ({
        phone: s.phone,
        twilioNumber: s.twilioNumber || null,
        expiresAt: s.expiresAt,
        createdAt: s.createdAt
      })),
      recentCalls
    });
  } catch (error) {
    console.error('Admin stats error:', error);
    return res.status(500).json({ error: 'Unable to fetch admin stats.' });
  }
});

app.get('/', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'dashboard.html'));
});

app.get('/health', (req, res) => {
  res.json({ status: 'ok', message: 'AI Call Assistant backend is running.' });
});

app.post('/login', (req, res) => {
  const { phone } = req.body;
  if (!phone || typeof phone !== 'string') {
    return res.status(400).json({ error: 'Phone number is required.' });
  }

  const normalizedPhone = phone.replace(/\D/g, '');
  if (normalizedPhone.length < 8) {
    return res.status(400).json({ error: 'Please provide a valid phone number.' });
  }

  const token = crypto.randomUUID();
  const expiresAt = Date.now() + SESSION_LIFETIME_MS;
  sessions.set(token, { phone: normalizedPhone, createdAt: Date.now(), expiresAt });

  return res.json({ token, phone: normalizedPhone, expiresAt });
});

app.post('/logout', (req, res) => {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Unauthorized. Missing bearer token.' });
  }

  const token = authHeader.substring(7);
  const session = sessions.get(token);
  if (!session) {
    return res.status(401).json({ error: 'Invalid or expired session token.' });
  }

  sessions.delete(token);
  if (session.twilioNumber) {
    twilioNumberToSessionToken.delete(session.twilioNumber);
  }

  return res.json({ status: 'logged_out' });
});

app.get('/call-history', async (req, res) => {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Unauthorized. Missing bearer token.' });
  }

  const token = authHeader.substring(7);
  const session = sessions.get(token);
  if (!session || isSessionExpired(session)) {
    sessions.delete(token);
    return res.status(401).json({ error: 'Invalid or expired session token.' });
  }

  try {
    const history = await database.getCallHistory(session.phone, 100);
    return res.json({ calls: history, phone: session.phone });
  } catch (error) {
    console.error('Call history error:', error);
    return res.status(500).json({ error: 'Unable to load call history.' });
  }
});

app.post('/register-number', (req, res) => {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Unauthorized. Missing bearer token.' });
  }

  const token = authHeader.substring(7);
  const session = sessions.get(token);
  if (!session || isSessionExpired(session)) {
    sessions.delete(token);
    return res.status(401).json({ error: 'Invalid or expired session token.' });
  }

  const { twilioNumber } = req.body;
  if (!twilioNumber || typeof twilioNumber !== 'string') {
    return res.status(400).json({ error: 'Twilio phone number is required.' });
  }

  const normalizedNumber = twilioNumber.trim();
  if (session.twilioNumber && session.twilioNumber !== normalizedNumber) {
    twilioNumberToSessionToken.delete(session.twilioNumber);
  }
  session.twilioNumber = normalizedNumber;
  twilioNumberToSessionToken.set(normalizedNumber, token);
  return res.json({ status: 'registered', twilioNumber: normalizedNumber });
});

app.post('/voice', (req, res) => {
  const toNumber = req.body.To;
  const fromNumber = req.body.From;
  const callSid = req.body.CallSid;
  if (!callSid) {
    return res.status(400).send('Missing CallSid');
  }

  const sessionToken = twilioNumberToSessionToken.get(toNumber);
  const session = sessionToken ? sessions.get(sessionToken) : null;
  let greeting = 'Hello, and welcome to the AI assistant. Please say your request after the tone.';
  
  if (session && !isSessionExpired(session)) {
    greeting = `Hello. You have reached the AI assistant for ${session.phone}. Please say your request after the tone.`;

    const callStartTime = Date.now();
    callConversations.set(callSid, {
      messages: [
        {
          role: 'system',
          content: 'You are an AI assistant answering a phone call. Keep responses concise, polite, and clear.'
        }
      ],
      startTime: callStartTime,
      callerId: fromNumber,
      phone: session.phone
    });
  } else {
    if (!callConversations.has(callSid)) {
      callConversations.set(callSid, {
        messages: [
          {
            role: 'system',
            content: 'You are an AI assistant answering a phone call. Keep responses concise, polite, and clear.'
          }
        ],
        startTime: Date.now(),
        callerId: fromNumber,
        phone: null
      });
    }
  }

  const twiml = `<?xml version="1.0" encoding="UTF-8"?>
<Response>
  <Say voice="alice">${greeting}</Say>
  <Gather input="speech" speechTimeout="auto" action="/gather" method="POST" language="en-US">
    <Say voice="alice">I am listening now.</Say>
  </Gather>
  <Say voice="alice">I did not hear anything. Goodbye.</Say>
  <Hangup/>
</Response>`;

  res.type('text/xml').send(twiml);
});

app.post('/gather', async (req, res) => {
  const callSid = req.body.CallSid;
  const speechText = req.body.SpeechResult;
  const callData = callConversations.get(callSid);

  if (!callSid || !callData) {
    return res.status(400).send('Invalid call session.');
  }

  if (!speechText || !speechText.trim()) {
    const retryTwiml = `<?xml version="1.0" encoding="UTF-8"?>
<Response>
  <Say voice="alice">I did not catch that. Please speak again.</Say>
  <Redirect>/voice</Redirect>
</Response>`;
    return res.type('text/xml').send(retryTwiml);
  }

  callData.messages.push({ role: 'user', content: speechText });
  const reply = await getOpenAIReply(callData.messages);
  callData.messages.push({ role: 'assistant', content: reply });

  const safeReply = reply.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  const twiml = `<?xml version="1.0" encoding="UTF-8"?>
<Response>
  <Say voice="alice">${safeReply}</Say>
  <Pause length="1"/>
  <Redirect>/voice</Redirect>
</Response>`;

  res.type('text/xml').send(twiml);
});

app.post('/hangup', async (req, res) => {
  const callSid = req.body.CallSid;
  const callData = callConversations.get(callSid);

  if (callData && callData.phone) {
    const duration = Math.round((Date.now() - callData.startTime) / 1000);
    const summary = callData.messages
      .filter(m => m.role !== 'system')
      .slice(0, 5)
      .map(m => `${m.role}: ${m.content}`)
      .join(' | ');

    const record = {
      callId: callSid,
      phone: callData.phone,
      callerId: callData.callerId,
      timestamp: callData.startTime,
      duration,
      summary
    };

    try {
      await database.saveCall(record);
      await database.saveTranscript(callSid, callData.messages);
    } catch (error) {
      console.error('Error saving call record:', error);
    }
  }

  callConversations.delete(callSid);
  return res.json({ status: 'call_ended' });
});

async function getOpenAIReply(messages) {
  if (!openAIKey) {
    throw new Error('OpenAI API key not configured on the server.');
  }

  const response = await fetch('https://api.openai.com/v1/chat/completions', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${openAIKey}`,
    },
    body: JSON.stringify({
      model: 'gpt-4o-mini',
      messages,
      temperature: 0.7,
    }),
  });

  if (!response.ok) {
    const errorBody = await response.text();
    console.error('OpenAI error:', errorBody);
    return 'I am having trouble processing your request right now. Please try again later.';
  }

  const data = await response.json();
  return data.choices?.[0]?.message?.content || 'I could not understand the response from the AI service.';
}

module.exports = { getOpenAIReply };

app.post('/chat', async (req, res) => {
  if (!openAIKey) {
    return res.status(500).json({ error: 'OpenAI API key not configured on the server.' });
  }

  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Unauthorized. Missing bearer token.' });
  }

  const token = authHeader.substring(7);
  const session = sessions.get(token);
  if (!session || isSessionExpired(session)) {
    sessions.delete(token);
    return res.status(401).json({ error: 'Invalid or expired session token.' });
  }

  const { messages } = req.body;
  if (!messages || !Array.isArray(messages)) {
    return res.status(400).json({ error: 'Messages array is required.' });
  }

  try {
    const response = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${openAIKey}`,
      },
      body: JSON.stringify({
        model: 'gpt-4o-mini',
        messages,
      }),
    });

    if (!response.ok) {
      const errorBody = await response.text();
      return res.status(response.status).json({ error: errorBody });
    }

    const data = await response.json();
    const reply = data.choices?.[0]?.message?.content || '';

    return res.json({ reply });
  } catch (error) {
    console.error('Chat proxy error:', error);
    return res.status(500).json({ error: 'Failed to call OpenAI service.' });
  }
});

app.post('/media-stream', (req, res) => {
  const twiml = `<?xml version="1.0" encoding="UTF-8"?>
<Response>
  <Connect>
    <Stream url="wss://your-backend.example.com/media-stream-websocket" />
  </Connect>
</Response>`;
  res.type('text/xml').send(twiml);
});

database.initializeDatabase()
  .then(() => {
    app.listen(port, () => {
      console.log(`AI Call Assistant backend listening on port ${port}`);
    });

    // Start Media Streams WebSocket server
    require('./media-streams');
  })
  .catch((err) => {
    console.error('Failed to initialize database:', err);
    process.exit(1);
  });
