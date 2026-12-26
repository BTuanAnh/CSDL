from datetime import date
from math import ceil

from flask import (
    Blueprint,
    render_template,
    request,
    redirect,
    url_for,
    current_app,
    abort
)

from utils.reporting import (
    reporting_cursor,
    call_reporting_procedure,
    get_overview_statistics
)


quahan_bp = Blueprint(
    "quahan",
    __name__,
    url_prefix="/quahan"
)


# ==================================================
# VALIDATION BỘ LỌC
# ==================================================

def parse_overdue_filters(args):

    try:

        q = args.get("q", "").strip()

        ma_phieu = args.get(
            "ma_phieu", ""
        ).strip().upper()

        ma_doc_gia = args.get(
            "ma_doc_gia", ""
        ).strip().upper()

        tu_ngay = args.get("tu_ngay", "").strip()
        trang_thai = args.get(
            "trang_thai",
            "DangQuaHan"
        ).strip()

        min_days = int(
            args.get("min_days", "1")
        )

        page = int(
            args.get("page", "1")
        )

        per_page = int(
            args.get("per_page", "10")
        )

        if len(q) > 255:
            raise ValueError()

        if len(ma_phieu) > 10:
            raise ValueError()

        if len(ma_doc_gia) > 10:
            raise ValueError()

        if trang_thai not in (
            "TatCa",
            "DangQuaHan",
            "DaTraTre"
        ):
            raise ValueError()

        if not 1 <= min_days <= 365000:
            raise ValueError()

        if not 1 <= page <= 1000000:
            raise ValueError()

        if per_page not in (10, 20, 50):
            raise ValueError()

        if tu_ngay:
            date.fromisoformat(tu_ngay)

        return {
            "q": q,
            "ma_phieu": ma_phieu,
            "ma_doc_gia": ma_doc_gia,
            "tu_ngay": tu_ngay,
            "min_days": min_days,
            "trang_thai": trang_thai,
            "page": page,
            "per_page": per_page
        }

    except (ValueError, TypeError):

        abort(
            400,
            description="Bộ lọc sách quá hạn không hợp lệ."
        )


# ==================================================
# LẤY DANH SÁCH BẰNG STORED PROCEDURE
# ==================================================

def get_overdue_by_procedure(cursor, filters):

    result_sets = call_reporting_procedure(
        cursor,
        "SP_DanhSachSachQuaHan",
        (
            filters["q"] or None,
            filters["ma_doc_gia"] or None,
            filters["ma_phieu"] or None,
            filters["min_days"],
            filters["page"],
            filters["per_page"]
        ),
        expected_sets=2
    )

    metadata_rows = result_sets[0]

    if len(metadata_rows) != 1:

        raise RuntimeError(
            "Metadata SP_DanhSachSachQuaHan "
            "phải trả về đúng một dòng."
        )

    metadata = metadata_rows[0]

    try:
        total = int(metadata["TongSoCuonQuaHan"])
    except (KeyError, TypeError, ValueError) as exc:
        raise RuntimeError(
            "Metadata SP_DanhSachSachQuaHan "
            "không có TongSoCuonQuaHan hợp lệ."
        ) from exc

    rows = result_sets[1]

    for row in rows:
        row["HoTen"] = row.get(
            "TenDocGia",
            row.get("HoTen")
        )
        row["NgayTra"] = None
        row["TinhTrangLucTra"] = None
        row["TrangThai"] = "DangQuaHan"

    return rows, total


# ==================================================
# TÌM KIẾM, LỌC TRẠNG THÁI VÀ LỊCH SỬ TRẢ TRỄ
# ==================================================

def search_overdue_books(cursor, filters):

    conditions = ["""
        (
            (
                ct.NgayTra IS NULL
                AND pm.HanTra < CURDATE()
            )
            OR
            (
                ct.NgayTra IS NOT NULL
                AND ct.NgayTra > pm.HanTra
            )
        )
    """]
    params = []

    if filters["trang_thai"] == "DangQuaHan":
        conditions.append("ct.NgayTra IS NULL")
    elif filters["trang_thai"] == "DaTraTre":
        conditions.append("ct.NgayTra IS NOT NULL")

    conditions.append("""
        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) >= %s
    """)
    params.append(filters["min_days"])

    if filters["ma_phieu"]:
        conditions.append("pm.MaPhieu = %s")
        params.append(filters["ma_phieu"])

    if filters["ma_doc_gia"]:
        conditions.append("dg.MaDocGia = %s")
        params.append(filters["ma_doc_gia"])

    if filters["tu_ngay"]:
        conditions.append("pm.HanTra >= %s")
        params.append(filters["tu_ngay"])

    if filters["q"]:
        conditions.append("""
            (
                LOCATE(%s, pm.MaPhieu) > 0
                OR LOCATE(%s, dg.MaDocGia) > 0
                OR LOCATE(%s, dg.HoTen) > 0
                OR LOCATE(
                    %s,
                    COALESCE(dg.SoDienThoai, '')
                ) > 0
                OR LOCATE(%s, s.TenSach) > 0
                OR LOCATE(%s, cs.MaCuonSach) > 0
            )
        """)
        params.extend([filters["q"]] * 6)

    where_sql = " AND ".join(conditions)
    from_sql = """
        FROM CHITIETMUON ct
        INNER JOIN PHIEUMUON pm
            ON ct.MaPhieu = pm.MaPhieu
        INNER JOIN DOCGIA dg
            ON pm.MaDocGia = dg.MaDocGia
        INNER JOIN CUONSACH cs
            ON ct.MaCuonSach = cs.MaCuonSach
        INNER JOIN SACH s
            ON cs.MaSach = s.MaSach
    """

    cursor.execute(
        f"""
        SELECT COUNT(*) AS Total
        {from_sql}
        WHERE {where_sql}
        """,
        tuple(params)
    )

    total = int(
        cursor.fetchone()["Total"]
    )

    offset = (
        filters["page"] - 1
    ) * filters["per_page"]

    cursor.execute(
        f"""
        SELECT
            ct.MaChiTiet,
            pm.MaPhieu,
            dg.MaDocGia,
            dg.HoTen,
            dg.SoDienThoai,
            s.TenSach,
            cs.MaCuonSach,
            pm.NgayMuon,
            pm.HanTra,
            ct.NgayTra,
            ct.TinhTrangLucTra,
            FN_SoNgayQuaHan(
                pm.HanTra,
                ct.NgayTra
            ) AS SoNgayQuaHan,
            CASE
                WHEN ct.NgayTra IS NULL
                    THEN 'DangQuaHan'
                ELSE 'DaTraTre'
            END AS TrangThai
        {from_sql}
        WHERE {where_sql}
        ORDER BY
            (ct.NgayTra IS NOT NULL) ASC,
            SoNgayQuaHan DESC,
            pm.MaPhieu ASC,
            ct.MaChiTiet ASC
        LIMIT %s OFFSET %s
        """,
        tuple(params) + (
            filters["per_page"],
            offset
        )
    )

    return cursor.fetchall(), total


def get_late_return_statistics(cursor):
    cursor.execute("""
        SELECT
            COUNT(*) AS SoLuotDaTraTre,
            COUNT(DISTINCT pm.MaPhieu)
                AS SoPhieuDaTraTre,
            COUNT(DISTINCT pm.MaDocGia)
                AS SoDocGiaDaTraTre,
            COALESCE(
                MAX(
                    DATEDIFF(
                        ct.NgayTra,
                        pm.HanTra
                    )
                ),
                0
            ) AS SoNgayTraTreLonNhat
        FROM CHITIETMUON ct
        INNER JOIN PHIEUMUON pm
            ON ct.MaPhieu = pm.MaPhieu
        WHERE ct.NgayTra IS NOT NULL
          AND ct.NgayTra > pm.HanTra
    """)

    return cursor.fetchone()


# ==================================================
# PHÂN TRANG
# ==================================================

def build_overdue_pagination(filters, total):

    page = filters["page"]
    per_page = filters["per_page"]

    total_pages = ceil(
        total / per_page
    )

    return {
        "page": page,
        "per_page": per_page,
        "total": total,
        "total_pages": total_pages,

        "start": (
            (page - 1) * per_page + 1
            if total > 0 else 0
        ),

        "end": min(
            page * per_page,
            total
        ),

        "has_prev": page > 1,

        "has_next": page < total_pages,

        "pages": list(range(
            max(1, page - 2),
            min(total_pages, page + 2) + 1
        ))
    }


# ==================================================
# ROUTE DANH SÁCH SÁCH QUÁ HẠN
# ==================================================

@quahan_bp.route("/")
def index():

    filters = parse_overdue_filters(
        request.args
    )

    try:

        with reporting_cursor() as cursor:

            stats = get_overview_statistics(
                cursor
            )

            late_stats = get_late_return_statistics(cursor)
            stats.update(late_stats)

            if (
                filters["q"]
                or filters["tu_ngay"]
                or filters["trang_thai"] != "DangQuaHan"
            ):

                rows, total = search_overdue_books(
                    cursor,
                    filters
                )

            else:

                rows, total = get_overdue_by_procedure(
                    cursor,
                    filters
                )

    except Exception:

        current_app.logger.exception(
            "Không thể tải danh sách sách quá hạn."
        )

        abort(500)

    pagination = build_overdue_pagination(
        filters,
        total
    )

    last_page = max(
        1,
        pagination["total_pages"]
    )

    if filters["page"] > last_page:

        filters["page"] = last_page

        return redirect(
            url_for(
                "quahan.index",
                **filters
            )
        )

    return render_template(
        "quahan/index.html",
        books=rows,
        filters=filters,
        pagination=pagination,
        stats=stats
    )