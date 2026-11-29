const {
  createHash,
  randomBytes,
  scrypt,
  timingSafeEqual,
} = require("node:crypto");
const { promisify } = require("node:util");
const db = require("./db");

const deriveKey = promisify(scrypt);

const express = require("express");

// EXPRESS
const app = express();
app.use(express.json());
app.get("/up", (_request, response) => {
  response.json({ status: "ok" });
});

// POST LOGIN LOGGER
app.post("/login", (_req, res, next) => {
  res.once("finish", () =>
    console.log(
      `[${new Date().toISOString()}] POST /login → ${res.statusCode}`,
    ),
  );
  next();
});
// LOGIN PROCESS
app.post("/login", async (request, response) => {
  const { customer_number, password } = request.body ?? {};
  const customerNumber = String(customer_number ?? "");

  if (
    !/^[1-9]\d{8}$/.test(customerNumber) ||
    typeof password !== "string" ||
    password.length === 0 ||
    password.length > 128
  ) {
    return response.status(400).json({ error: "Invalid login input" });
  }

  const customer = db
    .prepare(
      `
    SELECT customer_number, password_hash
    FROM customers
    WHERE customer_number = ?
  `,
    )
    .get(Number(customerNumber));

  // PASSWORD CHECKER
  const [salt, hash] = (customer?.password_hash ?? "").split(":");
  const expected = hash ? Buffer.from(hash, "hex") : Buffer.alloc(64);
  const actual = await deriveKey(password, salt || "demo-fallback-salt", 64);

  if (!timingSafeEqual(actual, expected) || !customer?.password_hash) {
    return response
      .status(401)
      .json({ error: "Invalid customer number or password" });
  }

  // TOKEN CREATION
  const token = randomBytes(32).toString("hex");
  const tokenHash = createHash("sha256").update(token).digest("hex");
  const expiresAt = Date.now() + 60 * 60 * 1000;

  db.prepare(
    `
    INSERT INTO sessions (token_hash, customer_number, expires_at)
    VALUES (?, ?, ?)
  `,
  ).run(tokenHash, customer.customer_number, expiresAt);

  response.set("Cache-Control", "no-store");
  return response.json({ token });
});

// GET /accounts
function requireSession(request, response, next) {
  const authorization = request.get("Authorization") ?? "";
  const match = /^Bearer ([a-f0-9]{64})$/i.exec(authorization);

  if (!match) {
    return response.status(401).json({ error: "Sign in required" });
  }

  const tokenHash = createHash("sha256").update(match[1]).digest("hex");
  const session = db
    .prepare(
      `
    SELECT customer_number
    FROM sessions
    WHERE token_hash = ? AND expires_at > ?
  `,
    )
    .get(tokenHash, Date.now());

  if (!session) {
    return response.status(401).json({ error: "Session expired or invalid" });
  }

  response.locals.customerNumber = session.customer_number;
  response.set("Cache-Control", "no-store");
  next();
}

app.get("/accounts", requireSession, (_request, response) => {
  const accounts = db
    .prepare(
      `
    SELECT customer_number, account_number, balance, nickname
    FROM accounts
    WHERE customer_number = ?
    ORDER BY account_number
  `,
    )
    .all(response.locals.customerNumber);

  response.json(accounts);
});

// Save a nickname only on an account owned by the signed-in customer.
app.patch("/accounts/:account_number", requireSession, (request, response) => {
  const { nickname } = request.body ?? {};

  if (typeof nickname !== "string") {
    return response.status(400).json({ error: "Nickname must be a string" });
  }

  const trimmedNickname = nickname.trim();

  if ([...trimmedNickname].length > 255 || trimmedNickname.includes("\0")) {
    return response.status(400).json({ error: "Invalid nickname" });
  }

  // A blank nickname clears the saved value.
  const updatedAccount = db
    .prepare(
      `
    UPDATE accounts
    SET nickname = ?
    WHERE account_number = ? AND customer_number = ?
    RETURNING customer_number, account_number, balance, nickname
  `,
    )
    .get(
      trimmedNickname || null,
      request.params.account_number,
      response.locals.customerNumber,
    );

  if (!updatedAccount) {
    return response.status(404).json({ error: "Account not found" });
  }

  return response.json(updatedAccount);
});

// LISTENER

app.listen(3000, "127.0.0.1", () => {
  console.log("Bank API running at http://127.0.0.1:3000");
});
