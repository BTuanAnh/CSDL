
import os

from datetime import timedelta
from dotenv import load_dotenv


load_dotenv()


class Config:

    # ==========================================
    # SECRET KEY
    # ==========================================

    SECRET_KEY = os.getenv("SECRET_KEY")

    # ==========================================
    # MYSQL DATABASE
    # ==========================================

    DB_HOST = os.getenv("DB_HOST", "localhost")

    DB_PORT = int(os.getenv("DB_PORT", "3306"))

    DB_USER = os.getenv("DB_USER", "root")

    DB_PASSWORD = os.getenv("DB_PASSWORD", "")

    DB_NAME = os.getenv(
        "DB_NAME",
        "QuanLyThuVienMini"
    )

    # ==========================================
    # SESSION SECURITY
    # ==========================================

    SESSION_COOKIE_NAME = "mini_library_session"

    SESSION_COOKIE_HTTPONLY = True

    SESSION_COOKIE_SAMESITE = "Lax"

    # False vì hiện tại chạy localhost bằng HTTP.
    # Khi triển khai HTTPS phải đổi thành True.
    SESSION_COOKIE_SECURE = False

    PERMANENT_SESSION_LIFETIME = timedelta(hours=2)

    SESSION_REFRESH_EACH_REQUEST = True

    # Thời gian đăng nhập tối đa: 8 giờ
    AUTH_MAX_SESSION_SECONDS = 8 * 60 * 60

    # ==========================================
    # CSRF PROTECTION
    # ==========================================

    WTF_CSRF_ENABLED = True

    WTF_CSRF_TIME_LIMIT = 2 * 60 * 60  # 2 giờ, tính bằng giây