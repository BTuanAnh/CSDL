import unittest
from unittest.mock import patch

from app import app
from routes.dashboard import get_dashboard_statistics


class ReportingIntegrationTest(unittest.TestCase):

    def test_dashboard_maps_overview_procedure_result(self):
        overview = {
            "TongSoDauSach": 7,
            "TongSoCuonSach": 15,
            "TongSoDocGia": 5,
            "SoCuonDangMuon": 4,
            "SoCuonCoSan": 8,
            "SoCuonQuaHan": 3,
            "SoCuonHuHong": 1,
            "SoCuonBiMat": 1,
            "SoCuonKhac": 1
        }

        with patch(
            "routes.dashboard.load_overview_statistics",
            return_value=overview
        ):
            stats = get_dashboard_statistics()

        self.assertEqual(stats["TongDauSach"], 7)
        self.assertEqual(stats["TongCuonSach"], 15)
        self.assertEqual(stats["TongDocGia"], 5)
        self.assertEqual(stats["DangMuon"], 4)
        self.assertEqual(stats["CoSan"], 8)
        self.assertEqual(stats["QuaHan"], 3)
        self.assertEqual(stats["KhongKhaDung"], 3)

    def test_reporting_blueprints_and_sidebar_routes_exist(self):
        rules = {
            rule.endpoint: rule
            for rule in app.url_map.iter_rules()
        }

        self.assertIn("quahan.index", rules)
        self.assertIn("thongke.index", rules)
        self.assertEqual(rules["quahan.index"].rule, "/quahan/")
        self.assertEqual(rules["thongke.index"].rule, "/thongke/")

        with app.test_request_context():
            sidebar = app.jinja_env.get_template(
                "partials/sidebar.html"
            ).render(
                g=__import__("flask").g,
                active_menu=None,
                request=__import__("flask").request
            )

        self.assertIn('href="/quahan/"', sidebar)
        self.assertIn('href="/thongke/"', sidebar)


if __name__ == "__main__":
    unittest.main(verbosity=2)
