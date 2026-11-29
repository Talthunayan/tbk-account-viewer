const path = require("node:path");
const { DatabaseSync } = require("node:sqlite");

const db = new DatabaseSync(path.join(__dirname, "bank.sqlite"));

db.exec(`
  PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS customers (
  customer_number INTEGER PRIMARY KEY
    CHECK (customer_number BETWEEN 100000000 AND 999999999),
  password_hash TEXT
);

  CREATE TABLE IF NOT EXISTS accounts (
    account_number TEXT PRIMARY KEY NOT NULL
      CHECK (length(account_number) = 9),
    customer_number INTEGER NOT NULL REFERENCES customers(customer_number),
    balance REAL NOT NULL,
    nickname TEXT CHECK (length(nickname) <= 255)
  );
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT NOT NULL PRIMARY KEY,
  customer_number INTEGER NOT NULL REFERENCES customers(customer_number),
  expires_at INTEGER NOT NULL
);
`);

// Hashing IMPORT
const { randomBytes, scryptSync } = require("node:crypto");

if (require.main === module) {
  db.prepare(
    `
    INSERT INTO customers (customer_number) VALUES (?)
    ON CONFLICT(customer_number) DO NOTHING
  `,
  ).run(123456789);

  //Hashing process
  const salt = randomBytes(16).toString("hex");
  const hash = scryptSync("demo1234", salt, 64).toString("hex");

  db.prepare(
    `
  UPDATE customers
  SET password_hash = ?
  WHERE customer_number = ? AND password_hash IS NULL
`,
  ).run(`${salt}:${hash}`, 123456789);

  const insertAccount = db.prepare(`
    INSERT INTO accounts (account_number, customer_number, balance, nickname)
    VALUES (?, ?, ?, ?)
    ON CONFLICT(account_number) DO NOTHING
  `);

  insertAccount.run("001234567", 123456789, 1250.75, "Savings");
  insertAccount.run("001234568", 123456789, 320.125, null);

  console.table(
    db.prepare("SELECT * FROM accounts ORDER BY account_number").all(),
  );
}

module.exports = db;
