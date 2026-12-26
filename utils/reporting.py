from contextlib import contextmanager

from database import get_db_connection


REPORTING_PROCEDURES = {
    "SP_DanhSachSachQuaHan",
    "SP_ThongKeTongQuan",
    "SP_ThongKeMuonTraTheoThoiGian",
    "SP_ThongKeSachMuonNhieuNhat",
    "SP_ThongKeTheoTheLoai"
}


@contextmanager
def reporting_cursor():

    conn = None
    cursor = None

    try:

        conn = get_db_connection()

        conn.start_transaction(
            isolation_level="REPEATABLE READ",
            readonly=True,
            consistent_snapshot=True
        )

        cursor = conn.cursor(dictionary=True)

        yield cursor

        conn.commit()

    except Exception:

        if conn is not None and conn.in_transaction:
            conn.rollback()

        raise

    finally:

        if cursor is not None:
            cursor.close()

        if conn is not None:
            conn.close()


def call_reporting_procedure(
    cursor,
    procedure_name,
    args=(),
    expected_sets=1
):

    if procedure_name not in REPORTING_PROCEDURES:

        raise ValueError(
            "Stored Procedure không được hỗ trợ."
        )

    cursor.callproc(procedure_name, args)

    result_sets = []

    for result in cursor.stored_results():

        try:

            rows = result.fetchall()

            columns = [
                column[0]
                for column in result.description
            ]

            normalized_rows = [
                row if isinstance(row, dict)
                else dict(zip(columns, row))
                for row in rows
            ]

            result_sets.append(normalized_rows)

        finally:

            result.close()

    if len(result_sets) != expected_sets:

        raise RuntimeError(
            f"{procedure_name}: "
            "Số lượng Result Set không hợp lệ."
        )

    return result_sets


def get_overview_statistics(cursor):

    result_sets = call_reporting_procedure(
        cursor,
        "SP_ThongKeTongQuan"
    )

    rows = result_sets[0]

    if len(rows) != 1:

        raise RuntimeError(
            "Kết quả thống kê tổng quan không hợp lệ."
        )

    return rows[0]


def load_overview_statistics():

    with reporting_cursor() as cursor:

        return get_overview_statistics(cursor)


def get_database_date(cursor):

    cursor.execute(
        "SELECT CURDATE() AS Today"
    )

    return cursor.fetchone()["Today"]