from flask import Flask, jsonify
import os
import pymysql
import time

app = Flask(__name__)

DB_HOST = os.environ.get("DB_HOST", "localhost")
DB_PORT = int(os.environ.get("DB_PORT", "3306"))
DB_USER = os.environ.get("DB_USER", "root")
DB_PASS = os.environ.get("DB_PASS", "root")
DB_NAME = os.environ.get("DB_NAME", "appdb")
BACKEND_ID = os.environ.get("BACKEND_ID", "unknown-backend")

def get_conn(retries=20, delay=1.0):
    last_err = None
    for _ in range(retries):
        try:
            conn = pymysql.connect(
                host=DB_HOST,
                port=DB_PORT,
                user=DB_USER,
                password=DB_PASS,
                database=DB_NAME,
                charset="utf8mb4",
                cursorclass=pymysql.cursors.DictCursor,
                autocommit=True,
                connect_timeout=3,
                read_timeout=5,
                write_timeout=5,
            )
            return conn
        except Exception as e:
            last_err = e
            time.sleep(delay)
    raise last_err

@app.route("/health")
def health():
    return "OK", 200

@app.route("/data")
def data():
    try:
        conn = get_conn()
        with conn.cursor() as cur:
            conn.ping(reconnect=True)
            cur.execute("SELECT NOW() AS ts, @@hostname AS mysql_host;")
            row = cur.fetchone()
        resp = {
            "timestamp": str(row["ts"]),
            "mysql_host": row["mysql_host"],
            "backend_id": BACKEND_ID
        }
        print(f"[{BACKEND_ID}] -> Connected to MySQL host {row['mysql_host']}")
        return jsonify(resp), 200
    except Exception as e:
        print(f"[{BACKEND_ID}] ERROR -> {e}")
        return jsonify({"error": str(e)}), 500

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
