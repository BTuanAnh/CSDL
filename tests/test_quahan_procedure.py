import unittest
from datetime import date
from unittest.mock import MagicMock, patch

from flask import g, render_template
from werkzeug.exceptions import BadRequest

from app import app
from routes.quahan import (
    get_overdue_by_procedure,
    parse_overdue_filters,
    search_overdue_books
)


class OverdueProcedureTest(unittest.TestCase):

    def test_reads_actual_metadata_and_passes_procedure_arguments(self):
        cursor = object()
        filters = {
            "q": "Cường",
            "ma_doc_gia": "DG003",
            "ma_phieu": "PM005",
            "min_days": 7,
            "page": 2,
            "per_page": 20
        }
        expected_rows = [
            {
                "MaPhieu": "PM005",
                "MaDocGia": "DG003",
                "MaCuonSach": "CS009",
                "TenDocGia": "Reader",
                "SoNgayQuaHan": 8
            }
        ]

        with patch(
            "routes.quahan.call_reporting_procedure",
            return_value=[
                [{
                    "TongSoCuonQuaHan": 21,
                    "TongSoPhieuQuaHan": 6,
                    "TongSoDocGiaQuaHan": 4,
                    "SoNgayQuaHanLonNhat": 30,
                    "SoNgayQuaHanTrungBinh": 12.5,
                    "Page": 2,
                    "PageSize": 20,
                    "TotalPages": 2
                }],
                expected_rows
            ]
        ) as call_procedure:
            rows, total = get_overdue_by_procedure(cursor, filters)

        self.assertEqual(
            rows,
            [{
                "MaPhieu": "PM005",
                "MaDocGia": "DG003",
                "MaCuonSach": "CS009",
                "TenDocGia": "Reader",
                "SoNgayQuaHan": 8,
                "HoTen": "Reader",
                "NgayTra": None,
                "TinhTrangLucTra": None,
                "TrangThai": "DangQuaHan"
            }]
        )
        self.assertEqual(total, 21)
        call_procedure.assert_called_once_with(
            cursor,
            "SP_DanhSachSachQuaHan",
            ("Cường", "DG003", "PM005", 7, 2, 20),
            expected_sets=2
        )

    def test_rejects_invalid_metadata_shape(self):
        with patch(
            "routes.quahan.call_reporting_procedure",
            return_value=[[], []]
        ):
            with self.assertRaisesRegex(
                RuntimeError,
                "phải trả về đúng một dòng"
            ):
                get_overdue_by_procedure(
                    object(),
                    {
                        "q": "",
                        "ma_doc_gia": "",
                        "ma_phieu": "",
                        "min_days": 1,
                        "page": 1,
                        "per_page": 10
                    }
                )

    def test_status_filter_defaults_to_current_overdue(self):
        filters = parse_overdue_filters({})

        self.assertEqual(filters["trang_thai"], "DangQuaHan")

    def test_invalid_status_filter_is_rejected(self):
        with self.assertRaises(BadRequest):
            parse_overdue_filters({
                "trang_thai": "invalid"
            })

    def test_search_includes_late_returns_and_uses_bound_filters(self):
        cursor = MagicMock()
        cursor.fetchone.side_effect = [
            {"Total": 1}
        ]
        cursor.fetchall.return_value = [{
            "MaPhieu": "PM005",
            "TrangThai": "DaTraTre"
        }]
        filters = {
            "trang_thai": "DaTraTre",
            "min_days": 5,
            "ma_phieu": "PM005",
            "ma_doc_gia": "DG003",
            "tu_ngay": "",
            "q": "reader",
            "page": 1,
            "per_page": 10
        }

        rows, total = search_overdue_books(cursor, filters)

        self.assertEqual(total, 1)
        self.assertEqual(rows[0]["TrangThai"], "DaTraTre")
        count_sql, count_params = cursor.execute.call_args_list[0].args
        page_sql, page_params = cursor.execute.call_args_list[1].args
        self.assertIn("ct.NgayTra IS NOT NULL", count_sql)
        self.assertIn("FN_SoNgayQuaHan", page_sql)
        self.assertIn("pm.MaPhieu = %s", count_sql)
        self.assertEqual(
            count_params,
            (5, "PM005", "DG003", "reader", "reader", "reader",
             "reader", "reader", "reader")
        )
        self.assertEqual(page_params[-2:], (10, 0))

    def test_overdue_template_renders_both_statuses_and_late_stat(self):
        filters = {
            "q": "",
            "ma_phieu": "",
            "ma_doc_gia": "",
            "tu_ngay": "",
            "min_days": 1,
            "trang_thai": "TatCa",
            "page": 1,
            "per_page": 10
        }
        pagination = {
            "page": 1,
            "per_page": 10,
            "total": 2,
            "total_pages": 1,
            "start": 1,
            "end": 2,
            "has_prev": False,
            "has_next": False,
            "pages": [1]
        }
        books = [
            {
                "MaPhieu": "PM001",
                "MaDocGia": "DG001",
                "HoTen": "Current overdue",
                "SoDienThoai": "0900000001",
                "TenSach": "Book one",
                "MaCuonSach": "CS001",
                "HanTra": date(2026, 12, 1),
                "NgayTra": None,
                "SoNgayQuaHan": 26,
                "TrangThai": "DangQuaHan"
            },
            {
                "MaPhieu": "PM002",
                "MaDocGia": "DG002",
                "HoTen": "Late return",
                "SoDienThoai": "0900000002",
                "TenSach": "Book two",
                "MaCuonSach": "CS002",
                "HanTra": date(2026, 12, 10),
                "NgayTra": date(2026, 12, 15),
                "SoNgayQuaHan": 5,
                "TrangThai": "DaTraTre"
            }
        ]
        stats = {
            "SoCuonQuaHan": 1,
            "SoPhieuQuaHan": 1,
            "SoDocGiaQuaHan": 1,
            "SoLuotDaTraTre": 1
        }

        with app.test_request_context("/quahan/"):
            g.current_user = {"VaiTro": "ADMIN"}
            html = render_template(
                "quahan/index.html",
                books=books,
                filters=filters,
                pagination=pagination,
                stats=stats
            )

        self.assertIn("Lượt đã trả trễ hạn", html)
        self.assertIn("Đang quá hạn", html)
        self.assertIn("Đã trả trễ hạn", html)
        self.assertIn("15/12/2026", html)
        self.assertIn("/phieumuon/PM001/tra-sach", html)
        self.assertNotIn("/phieumuon/PM002/tra-sach", html)


if __name__ == "__main__":
    unittest.main(verbosity=2)
