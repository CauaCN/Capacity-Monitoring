"""
================================================================================
  CAPACITY MONITORING — Python Report
  Exporta vw_capacity_report como .xlsx e envia por e-mail via Gmail.

  Pré-requisitos:
    pip install pyodbc pandas openpyxl python-dotenv

  Configuração:
    1. Copie python/.env.example para python/.env
    2. Preencha as variáveis no .env
    3. Execute: python report.py

  Configuração do Gmail:
    O Gmail não aceita senha normal via SMTP. É necessária uma Senha de App:
    https://myaccount.google.com/apppasswords
================================================================================
  Autor:     Cauã Novaes Albuquerque
  Criado em: 15/06/2026
================================================================================
"""

import os
import smtplib
import pyodbc
import pandas as pd
from datetime import datetime
from email.mime.multipart import MIMEMultipart
from email.mime.base import MIMEBase
from email.mime.text import MIMEText
from email import encoders
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter
from dotenv import load_dotenv

# Carrega variáveis do arquivo .env (na mesma pasta do script)
load_dotenv(os.path.join(os.path.dirname(__file__), ".env"))

# ── Configurações (lidas do .env) ─────────────────────────────────────────

DB_SERVER          = os.getenv("DB_SERVER", "localhost")
DB_NAME            = os.getenv("DB_NAME",   "master")
DB_USER            = os.getenv("DB_USER")
DB_PASSWORD        = os.getenv("DB_PASSWORD")

GMAIL_USER         = os.getenv("GMAIL_USER")
GMAIL_APP_PASSWORD = os.getenv("GMAIL_APP_PASSWORD")

EMAIL_TO           = [e.strip() for e in os.getenv("EMAIL_TO", "").split(",") if e.strip()]
EMAIL_SUBJECT      = f"Capacity Monitoring — {datetime.now():%d/%m/%Y}"

# ── Cores de risco ────────────────────────────────────────────────────────

RISK_COLORS = {
    "CRÍTICO": "FF0000",
    "ATENÇÃO": "FF8C00",
    "AVISO":   "FFD700",
    "OK":      "92D050",
}

# ─────────────────────────────────────────────────────────────────────────


def fetch_report() -> pd.DataFrame:
    conn_str = (
        f"DRIVER={{ODBC Driver 17 for SQL Server}};"
        f"SERVER={DB_SERVER};"
        f"DATABASE={DB_NAME};"
        f"UID={DB_USER};"
        f"PWD={DB_PASSWORD};"
        "TrustServerCertificate=yes;"
    )
    with pyodbc.connect(conn_str, timeout=30) as conn:
        cursor = conn.cursor()
        cursor.execute("SELECT * FROM dbo.vw_capacity_report")
        columns = [col[0] for col in cursor.description]
        rows    = cursor.fetchall()
        return pd.DataFrame.from_records(rows, columns=columns)


def export_to_xlsx(df: pd.DataFrame, filepath: str) -> None:
    from openpyxl import Workbook

    wb = Workbook()
    ws = wb.active
    ws.title = "Capacity Report"
    ws.freeze_panes = "A2"

    header_fill = PatternFill("solid", fgColor="1F3864")
    header_font = Font(color="FFFFFF", bold=True, size=10)
    body_font   = Font(size=10)
    border      = Border(
        left=Side(style="thin"), right=Side(style="thin"),
        top=Side(style="thin"),  bottom=Side(style="thin"),
    )

    for col_idx, col_name in enumerate(df.columns, start=1):
        cell           = ws.cell(row=1, column=col_idx, value=col_name)
        cell.fill      = header_fill
        cell.font      = header_font
        cell.border    = border
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)

    risk_col = list(df.columns).index("Risco") + 1 if "Risco" in df.columns else None

    for row_idx, row in enumerate(df.itertuples(index=False), start=2):
        for col_idx, value in enumerate(row, start=1):
            cell           = ws.cell(row=row_idx, column=col_idx, value=value)
            cell.font      = body_font
            cell.border    = border
            cell.alignment = Alignment(vertical="center")
            if risk_col and col_idx == risk_col and value in RISK_COLORS:
                cell.fill = PatternFill("solid", fgColor=RISK_COLORS[value])
                cell.font = Font(bold=True, size=10)

    for col_idx, col_name in enumerate(df.columns, start=1):
        max_len = max(
            len(str(col_name)),
            df.iloc[:, col_idx - 1].astype(str).str.len().max() if len(df) else 0,
        )
        ws.column_dimensions[get_column_letter(col_idx)].width = min(max_len + 4, 40)

    ws.auto_filter.ref = ws.dimensions
    wb.save(filepath)
    print(f"[✓] Arquivo salvo: {filepath}")


def send_email(filepath: str, row_count: int) -> None:
    msg = MIMEMultipart()
    msg["From"]    = GMAIL_USER
    msg["To"]      = ", ".join(EMAIL_TO)
    msg["Subject"] = EMAIL_SUBJECT

    body = (
        f"<p>Olá,</p>"
        f"<p>Segue o relatório de capacidade gerado em "
        f"<strong>{datetime.now():%d/%m/%Y às %H:%M}</strong>.</p>"
        f"<p>Registros: <strong>{row_count}</strong></p>"
        f"<p>Gerado automaticamente pelo Capacity Monitoring.</p>"
    )
    msg.attach(MIMEText(body, "html"))

    with open(filepath, "rb") as f:
        part = MIMEBase("application", "octet-stream")
        part.set_payload(f.read())
    encoders.encode_base64(part)
    part.add_header("Content-Disposition", f'attachment; filename="{os.path.basename(filepath)}"')
    msg.attach(part)

    with smtplib.SMTP("smtp.gmail.com", 587) as server:
        server.starttls()
        server.login(GMAIL_USER, GMAIL_APP_PASSWORD)
        server.sendmail(GMAIL_USER, EMAIL_TO, msg.as_string())

    print(f"[✓] E-mail enviado para: {', '.join(EMAIL_TO)}")


def main() -> None:
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    filepath  = f"capacity_report_{timestamp}.xlsx"

    print("[→] Consultando vw_capacity_report...")
    df = fetch_report()
    print(f"[✓] {len(df)} registros.")

    print("[→] Exportando Excel...")
    export_to_xlsx(df, filepath)

    print("[→] Enviando e-mail...")
    send_email(filepath, len(df))

    print("[✓] Concluído.")


if __name__ == "__main__":
    main()
