
from flask import (
    Blueprint,
    render_template,
    current_app
)

import mysql.connector

from database import get_db_connection
from utils.reporting import load_overview_statistics


# =====================================
# 1. KHỞI TẠO BLUEPRINT
# =====================================

dashboard_bp = Blueprint(
    "dashboard",
    __name__
)


# =====================================
# 2. TRUY VẤN THỐNG KÊ TỔNG QUAN
# =====================================

def get_overview(cursor):

    sql = """
        SELECT
            (SELECT COUNT(*) FROM SACH)
                AS TongDauSach,

            (SELECT COUNT(*) FROM CUONSACH)
                AS TongCuonSach,

            (SELECT COUNT(*) FROM DOCGIA)
                AS TongDocGia,

            (
                SELECT COUNT(DISTINCT MaCuonSach)
                FROM CHITIETMUON
                WHERE NgayTra IS NULL
            ) AS DangMuon,

            (
                SELECT COUNT(*)
                FROM CUONSACH cs
                WHERE cs.TinhTrangVatLy = 'Tot'
                AND NOT EXISTS (
                    SELECT 1
                    FROM CHITIETMUON ct
                    WHERE ct.MaCuonSach = cs.MaCuonSach
                      AND ct.NgayTra IS NULL
                )
            ) AS CoSan,

            (
                SELECT COUNT(DISTINCT ct.MaCuonSach)
                FROM CHITIETMUON ct
                INNER JOIN PHIEUMUON pm
                    ON ct.MaPhieu = pm.MaPhieu
                WHERE ct.NgayTra IS NULL
                  AND pm.HanTra < CURDATE()
            ) AS QuaHan
    """

    cursor.execute(sql)

    stats = cursor.fetchone()

    stats["KhongKhaDung"] = (
        stats["TongCuonSach"]
        - stats["DangMuon"]
        - stats["CoSan"]
    )

    return stats


def get_dashboard_statistics():
    """
    Ánh xạ kết quả SP_ThongKeTongQuan
    sang tên thống kê đang dùng trong dashboard.html.
    """
    overview = load_overview_statistics()

    dang_muon = int(
        overview.get("SoCuonDangMuon", 0) or 0
    )
    co_san = int(
        overview.get("SoCuonCoSan", 0) or 0
    )
    hu_hong = int(
        overview.get("SoCuonHuHong", 0) or 0
    )
    bi_mat = int(
        overview.get("SoCuonBiMat", 0) or 0
    )
    khac = int(
        overview.get("SoCuonKhac", 0) or 0
    )

    return {
        "TongDauSach": int(
            overview.get("TongSoDauSach", 0) or 0
        ),
        "TongCuonSach": int(
            overview.get("TongSoCuonSach", 0) or 0
        ),
        "TongDocGia": int(
            overview.get("TongSoDocGia", 0) or 0
        ),
        "DangMuon": dang_muon,
        "CoSan": co_san,
        "QuaHan": int(
            overview.get("SoCuonQuaHan", 0) or 0
        ),
        "KhongKhaDung": hu_hong + bi_mat + khac
    }


# =====================================
# 3. TOP 5 ĐẦU SÁCH ĐƯỢC MƯỢN NHIỀU
# =====================================

def get_top_books(cursor):

    sql = """
        SELECT
            s.MaSach,
            s.TenSach,
            COUNT(ct.MaChiTiet) AS LuotMuon

        FROM SACH s

        INNER JOIN CUONSACH cs
            ON s.MaSach = cs.MaSach

        INNER JOIN CHITIETMUON ct
            ON cs.MaCuonSach = ct.MaCuonSach

        GROUP BY
            s.MaSach,
            s.TenSach

        ORDER BY
            LuotMuon DESC,
            s.MaSach ASC

        LIMIT 5
    """

    cursor.execute(sql)

    return cursor.fetchall()


# =====================================
# 4. LƯỢT MƯỢN TRONG 6 THÁNG
# =====================================

def get_monthly_loans(cursor):

    sql = """
        SELECT
            DATE_FORMAT(
                pm.NgayMuon, '%Y-%m'
            ) AS Thang,

            COUNT(ct.MaChiTiet) AS LuotMuon

        FROM PHIEUMUON pm

        INNER JOIN CHITIETMUON ct
            ON pm.MaPhieu = ct.MaPhieu

        WHERE pm.NgayMuon >=
            DATE_FORMAT(
                DATE_SUB(
                    CURDATE(),
                    INTERVAL 5 MONTH
                ),
                '%Y-%m-01'
            )

        AND pm.NgayMuon <= CURDATE()

        GROUP BY
            DATE_FORMAT(
                pm.NgayMuon, '%Y-%m'
            )

        ORDER BY Thang ASC
    """

    cursor.execute(sql)

    rows = cursor.fetchall()

    # Chuyển kết quả SQL thành Dictionary
    monthly_map = {
        row["Thang"]: row["LuotMuon"]
        for row in rows
    }

    # Lấy ngày hiện tại từ MySQL
    cursor.execute(
        "SELECT CURDATE() AS Today"
    )

    today = cursor.fetchone()["Today"]

    labels = []
    values = []

    # Tạo đủ 6 tháng, kể cả tháng không có dữ liệu
    for offset in range(5, -1, -1):

        month_index = (
            today.year * 12
            + today.month - 1
            - offset
        )

        year, month_zero = divmod(
            month_index, 12
        )

        month = month_zero + 1

        key = f"{year:04d}-{month:02d}"

        label = f"{month:02d}/{year:04d}"

        labels.append(label)

        values.append(
            monthly_map.get(key, 0)
        )

    return {
        "labels": labels,
        "values": values
    }


# =====================================
# 5. PHIẾU MƯỢN GẦN ĐÂY
# =====================================

def get_recent_loans(cursor):

    sql = """
        SELECT
            pm.MaPhieu,
            dg.HoTen AS TenDocGia,
            nv.HoTen AS TenNhanVien,
            pm.NgayMuon,
            pm.HanTra,

            COUNT(ct.MaChiTiet) AS SoCuonSach,

            SUM(
                CASE
                    WHEN ct.NgayTra IS NULL THEN 1
                    ELSE 0
                END
            ) AS SoChuaTra,

            CASE
                WHEN SUM(
                    CASE
                        WHEN ct.NgayTra IS NULL THEN 1
                        ELSE 0
                    END
                ) = 0
                    THEN 'DaTra'

                WHEN pm.HanTra < CURDATE()
                    THEN 'QuaHan'

                ELSE 'DangMuon'

            END AS TrangThai

        FROM PHIEUMUON pm

        INNER JOIN DOCGIA dg
            ON pm.MaDocGia = dg.MaDocGia

        INNER JOIN NHANVIEN nv
            ON pm.MaNhanVien = nv.MaNhanVien

        INNER JOIN CHITIETMUON ct
            ON pm.MaPhieu = ct.MaPhieu

        GROUP BY
            pm.MaPhieu,
            dg.HoTen,
            nv.HoTen,
            pm.NgayMuon,
            pm.HanTra

        ORDER BY
            pm.NgayMuon DESC,
            pm.MaPhieu DESC

        LIMIT 5
    """

    cursor.execute(sql)

    return cursor.fetchall()


# =====================================
# 6. ROUTE DASHBOARD
# =====================================

@dashboard_bp.route("/")
def index():

    connection = None
    cursor = None

    try:

        # Kết nối MySQL
        connection = get_db_connection()

        cursor = connection.cursor(
            dictionary=True
        )

        # Thống kê tổng quan đồng bộ bằng
        # SP_ThongKeTongQuan.
        stats = get_dashboard_statistics()

        top_books = get_top_books(cursor)

        monthly_loans = get_monthly_loans(cursor)

        recent_loans = get_recent_loans(cursor)

        # Chuẩn bị dữ liệu cho Chart.js
        chart_data = {

            "status": {
                "labels": [
                    "Có sẵn",
                    "Đang mượn",
                    "Không khả dụng"
                ],

                "values": [
                    stats["CoSan"],
                    stats["DangMuon"],
                    stats["KhongKhaDung"]
                ]
            },

            "topBooks": {
                "labels": [
                    book["TenSach"]
                    for book in top_books
                ],

                "values": [
                    book["LuotMuon"]
                    for book in top_books
                ]
            },

            "monthly": monthly_loans
        }

        # Truyền dữ liệu sang HTML
        return render_template(
            "dashboard.html",
            stats=stats,
            chart_data=chart_data,
            recent_loans=recent_loans,
            error_message=None,
            active_menu="dashboard"
        )

    except mysql.connector.Error:

        current_app.logger.exception(
            "Loi truy van Dashboard"
        )

        return render_template(
            "dashboard.html",
            stats=None,
            chart_data=None,
            recent_loans=[],
            error_message=(
                "Không thể tải dữ liệu thống kê. "
                "Vui lòng kiểm tra kết nối MySQL."
            ),
            active_menu="dashboard"
        ), 503

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()
