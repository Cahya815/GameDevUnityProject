const express = require('express');
const cors = require('cors');
const os = require('os');
const path = require('path');
const config = require('./config');
const authRouter = require('./routes/auth');
const profileRouter = require('./routes/profile');
const gameRouter = require('./routes/game');
const azureBlob = require('./storage/azureBlob');

// Validate config at startup
config.validate();

const app = express();

// Middleware
app.use(cors({
  exposedHeaders: ['X-Handled-By']
})); // Enable CORS for all routes and expose backend VM header
app.use(express.json());

// Expose VM / container identity on every response for Azure Load Balancer visibility
app.use((req, res, next) => {
  res.setHeader('X-Handled-By', config.SERVER_INSTANCE);
  if (config.FORCE_CONNECTION_CLOSE) {
    res.setHeader('Connection', 'close');
  }
  next();
});

// Serve static frontend files (Web Dashboard)
app.use(express.static(path.join(__dirname, 'public')));

// Root route serves Web Dashboard
app.get('/', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Mount modular feature routes
app.use('/auth', authRouter);
app.use('/v1/profile', profileRouter);
app.use('/v1', gameRouter);

/**
 * Health check endpoint
 */
app.get('/health', (req, res) => {
  return res.status(200).json({
    status: 'ok',
    instance: config.SERVER_INSTANCE,
    hostname: os.hostname(),
    storage: {
      provider: 'azure-blob',
      container: config.AZURE_CONTAINER_NAME || 'avatars'
    },
    timestamp: new Date().toISOString()
  });
});

/**
 * 404 handler
 */
app.use((req, res) => {
  return res.status(404).json({
    success: false,
    error: 'Endpoint not found',
    data: null
  });
});

/**
 * Error handler
 */
app.use((err, req, res, next) => {
  console.error('[Unhandled Error]', err.message);
  return res.status(500).json({
    success: false,
    error: 'Internal server error: ' + err.message,
    data: null
  });
});

// Start server only when run directly
if (require.main === module) {
  const PORT = config.PORT;
  app.listen(PORT, async () => {
    console.log(`🚀 Server [${config.SERVER_INSTANCE}] running on port ${PORT} (${config.NODE_ENV})`);
    // Try to initialize Azure storage container
    try {
      await azureBlob.ensureContainerExists();
    } catch (e) {
      // Non-blocking
    }
  });
}

module.exports = app;
