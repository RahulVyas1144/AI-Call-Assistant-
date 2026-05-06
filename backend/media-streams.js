const WebSocket = require('ws');
const { getOpenAIReply } = require('./server'); // We'll need to export this

// WebSocket server for Twilio Media Streams
const wss = new WebSocket.Server({ port: 8080 });

wss.on('connection', (ws, req) => {
  console.log('New Media Stream connection');

  let callSid = null;
  let conversation = [
    {
      role: 'system',
      content: 'You are an AI assistant answering a phone call. Keep responses concise, polite, and clear.'
    }
  ];

  ws.on('message', async (data) => {
    try {
      const message = JSON.parse(data.toString());

      if (message.event === 'connected') {
        console.log('Media stream connected');
        return;
      }

      if (message.event === 'start') {
        callSid = message.start.callSid;
        console.log(`Call started: ${callSid}`);
        return;
      }

      if (message.event === 'media' && message.media && message.media.payload) {
        // This is where we'd process audio data
        // For now, we'll just acknowledge
        console.log('Received media data');
        return;
      }

      if (message.event === 'stop') {
        console.log(`Call ended: ${callSid}`);
        return;
      }

    } catch (error) {
      console.error('WebSocket message error:', error);
    }
  });

  ws.on('close', () => {
    console.log('Media Stream connection closed');
  });

  ws.on('error', (error) => {
    console.error('WebSocket error:', error);
  });
});

console.log('Media Streams WebSocket server listening on port 8080');

module.exports = { wss };
