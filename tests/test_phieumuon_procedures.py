import unittest
from unittest.mock import MagicMock

from routes.phieumuon import call_stored_procedure


class LoanStoredProcedureTest(unittest.TestCase):

    def test_detail_procedure_is_allowed(self):
        cursor = MagicMock()
        cursor.stored_results.return_value = []

        result_sets = call_stored_procedure(
            cursor,
            "SP_ChiTietPhieuMuon",
            ("PM005",)
        )

        self.assertEqual(result_sets, [])
        cursor.callproc.assert_called_once_with(
            "SP_ChiTietPhieuMuon",
            ("PM005",)
        )

    def test_unknown_procedure_remains_blocked(self):
        cursor = MagicMock()

        with self.assertRaisesRegex(
            ValueError,
            "Stored Procedure không được phép gọi"
        ):
            call_stored_procedure(
                cursor,
                "SP_NotAllowed"
            )

        cursor.callproc.assert_not_called()


if __name__ == "__main__":
    unittest.main(verbosity=2)
