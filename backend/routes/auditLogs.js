const express = require('express');
const router = express.Router();

const ALLOWED_APPS = new Set(['admin_sam', 'sam_calculator']);

// GET /api/audit-logs?app_name=&limit=150
router.get('/', async (req, res) => {
  try {
    const pool = req.app.get('dbPool');
    if (!pool) {
      return res.status(500).json({ error: 'Database pool is not configured' });
    }

    const role = (req.user?.role || '').toString().toLowerCase();
    if (!['super_admin', 'admin', 'supervisor'].includes(role)) {
      return res.status(403).json({ error: 'Forbidden' });
    }

    const rawApp = (req.query.app_name || '').toString().trim();
    const limitRaw = parseInt(req.query.limit || '150', 10);
    const limit = Number.isFinite(limitRaw)
      ? Math.min(Math.max(limitRaw, 1), 500)
      : 150;

    let query = `
      SELECT id, app_name, actor_id, actor_name, actor_role, action_type, summary, target_id, success, created_at
      FROM audit_logs
    `;
    const params = [];

    if (rawApp && rawApp !== 'all' && ALLOWED_APPS.has(rawApp)) {
      params.push(rawApp);
      query += ' WHERE app_name = $1';
    }

    params.push(limit);
    query += ` ORDER BY created_at DESC, id DESC LIMIT $${params.length}`;

    const result = await pool.query(query, params);
    return res.json({ logs: result.rows });
  } catch (err) {
    console.error('GET /api/audit-logs error:', err);
    return res.status(500).json({ error: 'Failed to load audit logs' });
  }
});

// POST /api/audit-logs
router.post('/', async (req, res) => {
  try {
    const pool = req.app.get('dbPool');
    if (!pool) {
      return res.status(500).json({ error: 'Database pool is not configured' });
    }

    const body = req.body || {};
    const rawApp = (body.app_name || body.appName || '').toString().trim();
    const appName = ALLOWED_APPS.has(rawApp) ? rawApp : 'admin_sam';

    const actorId = (body.actor_id || body.actorId || req.user?.id || 'unknown')
      .toString()
      .slice(0, 120);
    const actorName = (body.actor_name || body.actorName || req.user?.name || 'مستخدم')
      .toString()
      .slice(0, 160);
    const actorRole = (body.actor_role || body.actorRole || req.user?.role || 'unknown')
      .toString()
      .slice(0, 60);
    const actionType = (body.action_type || body.actionType || 'event')
      .toString()
      .slice(0, 80);
    const summary = (body.summary || '').toString().trim().slice(0, 1000);
    const rawTarget = body.target_id || body.targetId;
    const targetId = rawTarget ? String(rawTarget).slice(0, 120) : null;
    const success = body.success !== false;

    if (!summary) {
      return res.status(400).json({ error: 'summary is required' });
    }

    const result = await pool.query(
      `INSERT INTO audit_logs
        (app_name, actor_id, actor_name, actor_role, action_type, summary, target_id, success, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())
       RETURNING id, app_name, actor_id, actor_name, actor_role, action_type, summary, target_id, success, created_at`,
      [appName, actorId, actorName, actorRole, actionType, summary, targetId, success]
    );

    return res.status(201).json({ log: result.rows[0] });
  } catch (err) {
    console.error('POST /api/audit-logs error:', err);
    return res.status(500).json({ error: 'Failed to save audit log' });
  }
});

module.exports = router;
