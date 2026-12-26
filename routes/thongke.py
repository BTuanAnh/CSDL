from datetime import date, timedelta

from flask import (
    Blueprint,
    render_template,
    request,
    current_app,
    abort
)

from werkzeug.exceptions import HTTPException

from utils.reporting import (
    reporting_cursor,
    call_reporting_procedure,
    get_overview_statistics,
    get_database_date
)


thongke_bp = Blueprint(
    "thongke",
    __name__,
    url_prefix="/thongke"
)


# ==================================================
# VALIDATION BỘ LỌC THỐNG KÊ
# ==================================================

def parse_statistics_filters(args, today):

    try:

        default_start = today.replace(
            month=1,
            day=1
        )

        tu_ngay = date.fromisoformat(
            args.get(
                "tu_ngay",
                default_start.isoformat()
            )
        )

        den_ngay = date.fromisoformat(
            args.get(
                "den_ngay",
                today.isoformat()
            )
        )

        kieu = args.get(
            "kieu", "THANG"
        ).strip().upper()

        top = int(
            args.get("top", "5")
        )

        if tu_ngay > den_ngay:
            raise ValueError(
                "Ngày bắt đầu phải trước hoặc bằng ngày kết thúc."
            )

        if den_ngay > today:
            raise ValueError(
                "Ngày kết thúc không được ở tương lai."
            )

        if kieu not in ("NGAY", "THANG", "NAM"):
            raise ValueError(
                "Kiểu thống kê không hợp lệ."
            )

        if top not in (5, 10, 20):
            raise ValueError(
                "Số lượng sách xếp hạng không hợp lệ."
            )

        # Giới hạn tối đa 366 mốc thời gian,
        # phù hợp với Stored Procedure hiện tại.

        if kieu == "NGAY":

            buckets = (
                den_ngay - tu_ngay
            ).days + 1

        elif kieu == "THANG":

            buckets = (
                (den_ngay.year - tu_ngay.year) * 12
                + den_ngay.month
                - tu_ngay.month
                + 1
            )

        else:

            buckets = (
                den_ngay.year - tu_ngay.year + 1
            )

        if buckets > 366:

            raise ValueError(
                "Khoảng thống kê quá lớn. "
                "Vui lòng chọn tối đa 366 mốc thời gian."
            )

        return {
            "tu_ngay": tu_ngay,
            "den_ngay": den_ngay,
            "kieu": kieu,
            "top": top
        }

    except (ValueError, TypeError) as exc:

        abort(
            400,
            description=(
                str(exc)
                if str(exc)
                else "Bộ lọc thống kê không hợp lệ."
            )
        )


# ==================================================
# CHUYỂN DỮ LIỆU MYSQL SANG JSON
# ==================================================

def numeric(value):

    return int(value or 0)


def build_chart_data(
    overview,
    timeline,
    top_books,
    categories
):

    return {

        # 1. Biểu đồ mượn - trả.

        "timeline": {

            "labels": [
                str(row["NhanThoiGian"])
                for row in timeline
            ],

            "borrowed": [
                numeric(row["SoLuotMuon"])
                for row in timeline
            ],

            "returned": [
                numeric(row["SoLuotTra"])
                for row in timeline
            ],

            "on_time": [
                numeric(row["SoLuotTraDungHan"])
                for row in timeline
            ],

            "late": [
                numeric(row["SoLuotTraTreHan"])
                for row in timeline
            ]
        },

        # 2. Trạng thái cuốn sách.

        "book_status": {

            "labels": [
                "Có sẵn",
                "Đang mượn",
                "Hư hỏng",
                "Bị mất",
                "Khác"
            ],

            "values": [

                numeric(
                    overview["SoCuonCoSan"]
                ),

                numeric(
                    overview["SoCuonDangMuon"]
                ),

                numeric(
                    overview["SoCuonHuHong"]
                ),

                numeric(
                    overview["SoCuonBiMat"]
                ),

                numeric(
                    overview["SoCuonKhac"]
                )
            ]
        },

        # 3. Trả đúng hạn / trễ hạn.

        "return_status": {

            "labels": [
                "Trả đúng hạn",
                "Trả trễ hạn"
            ],

            "values": [

                sum(
                    numeric(row["SoLuotTraDungHan"])
                    for row in timeline
                ),

                sum(
                    numeric(row["SoLuotTraTreHan"])
                    for row in timeline
                )
            ]
        },

        # 4. Top sách được mượn nhiều.

        "top_books": {

            "labels": [
                row["TenSach"]
                for row in top_books
            ],

            "values": [
                numeric(row["SoLuotMuon"])
                for row in top_books
            ]
        },

        # 5, 6. Thống kê thể loại.

        "categories": {

            "labels": [
                row["TenTheLoai"]
                for row in categories
            ],

            "titles": [
                numeric(row["SoDauSach"])
                for row in categories
            ],

            "copies": [
                numeric(row["TongSoCuonSach"])
                for row in categories
            ],

            "borrowed": [
                numeric(row["TongSoLuotMuon"])
                for row in categories
            ],

            "returned": [
                numeric(row["TongSoLuotTra"])
                for row in categories
            ]
        }
    }


# ==================================================
# ROUTE THỐNG KÊ
# ==================================================

@thongke_bp.route("/")
def index():

    try:

        with reporting_cursor() as cursor:

            today = get_database_date(
                cursor
            )

            filters = parse_statistics_filters(
                request.args,
                today
            )

            # 1. Thống kê tổng quan.

            overview = get_overview_statistics(
                cursor
            )

            # 2. Thống kê mượn - trả theo thời gian.

            timeline = call_reporting_procedure(
                cursor,
                "SP_ThongKeMuonTraTheoThoiGian",
                (
                    filters["tu_ngay"],
                    filters["den_ngay"],
                    filters["kieu"]
                )
            )[0]

            # 3. Top sách được mượn nhiều nhất.

            top_books = call_reporting_procedure(
                cursor,
                "SP_ThongKeSachMuonNhieuNhat",
                (
                    filters["top"],
                    filters["tu_ngay"],
                    filters["den_ngay"]
                )
            )[0]

            # 4. Thống kê theo thể loại.

            categories = call_reporting_procedure(
                cursor,
                "SP_ThongKeTheoTheLoai"
            )[0]

        # Chuyển dữ liệu biểu đồ sang
        # các kiểu JSON đơn giản.

        chart_data = build_chart_data(
            overview,
            timeline,
            top_books,
            categories
        )

        period_summary = {

            "SoPhieuMuon": sum(
                numeric(row["SoPhieuMuon"])
                for row in timeline
            ),

            "SoLuotMuon": sum(
                numeric(row["SoLuotMuon"])
                for row in timeline
            ),

            "SoLuotTra": sum(
                numeric(row["SoLuotTra"])
                for row in timeline
            ),

            "SoLuotTraDungHan": sum(
                numeric(row["SoLuotTraDungHan"])
                for row in timeline
            ),

            "SoLuotTraTreHan": sum(
                numeric(row["SoLuotTraTreHan"])
                for row in timeline
            )
        }

        total_returned = period_summary[
            "SoLuotTra"
        ]

        period_summary["TyLeTraDungHan"] = (

            round(
                period_summary["SoLuotTraDungHan"]
                / total_returned * 100,
                2
            )

            if total_returned > 0
            else None
        )

    except HTTPException:

        raise

    except Exception:

        current_app.logger.exception(
            "Không thể tải dữ liệu thống kê."
        )

        abort(500)

    return render_template(
        "thongke/index.html",
        overview=overview,
        timeline=timeline,
        top_books=top_books,
        categories=categories,
        chart_data=chart_data,
        filters=filters,
        today=today,
        period_summary=period_summary
    )