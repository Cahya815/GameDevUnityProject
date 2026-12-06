const express = require('express');
const { logMissionResult, getMissionLogs, getLeaderboardTop } = require('../db/supabase');
const { authenticateToken } = require('../middleware/auth');

const router = express.Router();

/**
 * Parse bounded positive integer query limit safely.
 * @param {string|undefined} raw - Raw query limit string
 * @param {number} fallback - Default limit if missing or invalid
 * @returns {number} Clamped limit between 1 and 100
 */
function parseBoundedLimit(raw, fallback) {
  const parsed = parseInt(raw, 10);
  if (Number.isNaN(parsed)) return fallback;
  return Math.max(1, Math.min(parsed, 100));
}

/**
 * POST /v1/saves
 * Save mission result (game_logs table)
 * PROTECTED: Requires JWT token in Authorization header
 */
router.post('/saves', authenticateToken, async (req, res) => {
  try {
    const { playerName, firesExtinguished, duration } = req.body;

    if (!playerName || firesExtinguished === undefined || duration === undefined) {
      return res.status(400).json({
        success: false,
        error: 'Missing playerName, firesExtinguished, or duration',
        data: null
      });
    }

    const result = await logMissionResult(playerName, firesExtinguished, duration);

    return res.status(200).json({
      success: true,
      data: result,
      error: null
    });
  } catch (err) {
    console.error('[POST /v1/saves Error]', err.message);
    return res.status(500).json({
      success: false,
      error: 'Failed to save mission result',
      data: null
    });
  }
});

/**
 * GET /v1/saves
 * Retrieve all mission logs
 */
router.get('/saves', async (req, res) => {
  try {
    const limit = parseBoundedLimit(req.query.limit, 100);
    const result = await getMissionLogs(limit);

    return res.status(200).json({
      success: true,
      data: result,
      error: null
    });
  } catch (err) {
    console.error('[GET /v1/saves Error]', err.message);
    return res.status(500).json({
      success: false,
      error: 'Failed to retrieve mission logs',
      data: null
    });
  }
});

/**
 * GET /v1/leaderboard/top
 * Fetch top players by fires extinguished (global leaderboard)
 */
router.get('/leaderboard/top', async (req, res) => {
  try {
    const limit = parseBoundedLimit(req.query.limit, 10);
    const result = await getLeaderboardTop(limit);

    return res.status(200).json({
      success: true,
      data: result,
      error: null
    });
  } catch (err) {
    console.error('[GET /v1/leaderboard/top Error]', err.message);
    return res.status(500).json({
      success: false,
      error: 'Failed to retrieve leaderboard',
      data: null
    });
  }
});

module.exports = router;
