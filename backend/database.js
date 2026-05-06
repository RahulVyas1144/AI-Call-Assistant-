const sqlite3 = require('sqlite3').verbose();
const path = require('path');

const DB_PATH = path.join(__dirname, 'callhistory.db');

let db = null;

function initializeDatabase() {
  return new Promise((resolve, reject) => {
    db = new sqlite3.Database(DB_PATH, (err) => {
      if (err) {
        console.error('Error opening database:', err);
        reject(err);
      } else {
        console.log('Connected to SQLite database at', DB_PATH);
        createTables()
          .then(() => resolve(db))
          .catch(reject);
      }
    });
  });
}

function createTables() {
  return new Promise((resolve, reject) => {
    db.serialize(() => {
      // Calls table
      db.run(`
        CREATE TABLE IF NOT EXISTS calls (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          callId TEXT UNIQUE,
          phone TEXT NOT NULL,
          callerId TEXT NOT NULL,
          timestamp INTEGER NOT NULL,
          duration INTEGER NOT NULL,
          summary TEXT,
          createdAt DATETIME DEFAULT CURRENT_TIMESTAMP
        )
      `, (err) => {
        if (err) {
          console.error('Error creating calls table:', err);
          reject(err);
        } else {
          console.log('Calls table ready');
        }
      });

      // Transcripts table (for detailed conversation history)
      db.run(`
        CREATE TABLE IF NOT EXISTS transcripts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          callId TEXT NOT NULL,
          role TEXT NOT NULL,
          content TEXT NOT NULL,
          sequence INTEGER NOT NULL,
          createdAt DATETIME DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY(callId) REFERENCES calls(callId)
        )
      `, (err) => {
        if (err) {
          console.error('Error creating transcripts table:', err);
          reject(err);
        } else {
          console.log('Transcripts table ready');
        }
      });

      // Sessions table (backup for session management)
      db.run(`
        CREATE TABLE IF NOT EXISTS sessions (
          token TEXT PRIMARY KEY,
          phone TEXT NOT NULL,
          twilioNumber TEXT,
          createdAt INTEGER NOT NULL,
          expiresAt INTEGER NOT NULL
        )
      `, (err) => {
        if (err) {
          console.error('Error creating sessions table:', err);
          reject(err);
        } else {
          console.log('Sessions table ready');
          resolve();
        }
      });
    });
  });
}

function getDatabase() {
  return db;
}

function saveCall(callData) {
  return new Promise((resolve, reject) => {
    if (!db) {
      reject(new Error('Database not initialized'));
      return;
    }

    const { callId, phone, callerId, timestamp, duration, summary } = callData;

    db.run(
      `INSERT OR REPLACE INTO calls (callId, phone, callerId, timestamp, duration, summary)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [callId, phone, callerId, timestamp, duration, summary],
      function(err) {
        if (err) {
          console.error('Error saving call:', err);
          reject(err);
        } else {
          resolve(this.lastID);
        }
      }
    );
  });
}

function saveTranscript(callId, messages) {
  return new Promise((resolve, reject) => {
    if (!db) {
      reject(new Error('Database not initialized'));
      return;
    }

    db.serialize(() => {
      messages.forEach((msg, index) => {
        db.run(
          `INSERT INTO transcripts (callId, role, content, sequence)
           VALUES (?, ?, ?, ?)`,
          [callId, msg.role, msg.content, index],
          (err) => {
            if (err) {
              console.error('Error saving transcript:', err);
              reject(err);
            }
          }
        );
      });
      resolve();
    });
  });
}

function getCallHistory(phone, limit = 50) {
  return new Promise((resolve, reject) => {
    if (!db) {
      reject(new Error('Database not initialized'));
      return;
    }

    db.all(
      `SELECT * FROM calls WHERE phone = ? ORDER BY timestamp DESC LIMIT ?`,
      [phone, limit],
      (err, rows) => {
        if (err) {
          console.error('Error fetching call history:', err);
          reject(err);
        } else {
          resolve(rows || []);
        }
      }
    );
  });
}

function getCallTranscript(callId) {
  return new Promise((resolve, reject) => {
    if (!db) {
      reject(new Error('Database not initialized'));
      return;
    }

    db.all(
      `SELECT role, content FROM transcripts WHERE callId = ? ORDER BY sequence ASC`,
      [callId],
      (err, rows) => {
        if (err) {
          console.error('Error fetching transcript:', err);
          reject(err);
        } else {
          resolve(rows || []);
        }
      }
    );
  });
}

function getAllCallsStats() {
  return new Promise((resolve, reject) => {
    if (!db) {
      reject(new Error('Database not initialized'));
      return;
    }

    db.all(
      `SELECT phone, COUNT(*) as count, SUM(duration) as totalDuration
       FROM calls GROUP BY phone ORDER BY count DESC`,
      (err, rows) => {
        if (err) {
          console.error('Error fetching call stats:', err);
          reject(err);
        } else {
          resolve(rows || []);
        }
      }
    );
  });
}

function closeDatabase() {
  return new Promise((resolve, reject) => {
    if (db) {
      db.close((err) => {
        if (err) {
          console.error('Error closing database:', err);
          reject(err);
        } else {
          console.log('Database closed');
          resolve();
        }
      });
    } else {
      resolve();
    }
  });
}

module.exports = {
  initializeDatabase,
  getDatabase,
  saveCall,
  saveTranscript,
  getCallHistory,
  getCallTranscript,
  getAllCallsStats,
  closeDatabase
};
