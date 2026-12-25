-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.5: XAY DUNG FUNCTION
-- DBMS: MySQL 8.0.43
-- ==================================================

USE QuanLyThuVienMini;

#Kiểm tra phiên bản và database
SELECT
    VERSION() AS MySQLVersion,
    DATABASE() AS CurrentDatabase,
    CURRENT_USER() AS CurrentUser,
    CURDATE() AS NgayHienTai;

#Kiểm tra Function hiện có
SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    DATA_TYPE,
    IS_DETERMINISTIC,
    SQL_DATA_ACCESS
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'FUNCTION';

#Kiểm tra cấu hình Binary Logging
SHOW VARIABLES LIKE 'log_bin';

SHOW VARIABLES LIKE 'log_bin_trust_function_creators';

SHOW VARIABLES LIKE 'binlog_format';

#Kiểm tra View hiện tại
SHOW CREATE VIEW VW_SachQuaHan;




#Triển khai Function FN_SoNgayQuaHan
#Xây dựng Function
-- ==================================================
-- FUNCTION 01: FN_SoNgayQuaHan
-- Tinh so ngay qua han cua mot luot muon sach
-- ==================================================

DELIMITER $$

CREATE FUNCTION FN_SoNgayQuaHan (
    p_HanTra DATE,
    p_NgayTra DATE
)
RETURNS INT
NOT DETERMINISTIC
NO SQL
SQL SECURITY INVOKER
BEGIN

    IF p_HanTra IS NULL THEN
        RETURN NULL;
    END IF;

    RETURN GREATEST(
        DATEDIFF(
            COALESCE(p_NgayTra, CURDATE()),
            p_HanTra
        ),
        0
    );

END$$

DELIMITER ;






#Kiểm tra Function FN_SoNgayQuaHan
SHOW FUNCTION STATUS
WHERE Db = DATABASE();

SHOW CREATE FUNCTION FN_SoNgayQuaHan;

SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    DATA_TYPE,
    IS_DETERMINISTIC,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'FUNCTION';

SELECT
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DATA_TYPE
FROM INFORMATION_SCHEMA.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
    AND SPECIFIC_NAME = 'FN_SoNgayQuaHan'
    AND ROUTINE_TYPE = 'FUNCTION'
ORDER BY ORDINAL_POSITION;


#Kiểm thử Function độc lập
#Kiểm thử các trường hợp nghiệp vụ cơ bản
#Test Case 01 – Trả sách trước hạn
SELECT FN_SoNgayQuaHan(
    '2026-12-15',
    '2026-12-10'
) AS SoNgayQuaHan;

#Test Case 02 – Trả sách đúng hạn
SELECT FN_SoNgayQuaHan(
    '2026-12-15',
    '2026-12-15'
) AS SoNgayQuaHan;

#Test Case 03 – Trả sách quá hạn một ngày
SELECT FN_SoNgayQuaHan(
    '2026-12-15',
    '2026-12-16'
) AS SoNgayQuaHan;

#Test Case 04 – Trả sách quá hạn nhiều ngày
SELECT FN_SoNgayQuaHan(
    '2026-12-15',
    '2026-12-25'
) AS SoNgayQuaHan;

#Kiểm thử trường hợp sách chưa trả
#Test Case 05 – Chưa trả và chưa đến hạn
SELECT FN_SoNgayQuaHan(
    DATE_ADD(CURDATE(), INTERVAL 7 DAY),
    NULL
) AS SoNgayQuaHan;

#Test Case 06 – Chưa trả và đến hạn hôm nay
SELECT FN_SoNgayQuaHan(
    CURDATE(),
    NULL
) AS SoNgayQuaHan;

#Test Case 07 – Chưa trả và quá hạn một ngày
SELECT FN_SoNgayQuaHan(
    DATE_SUB(CURDATE(), INTERVAL 1 DAY),
    NULL
) AS SoNgayQuaHan;

#Test Case 08 – Chưa trả và quá hạn 30 ngày
SELECT FN_SoNgayQuaHan(
    DATE_SUB(CURDATE(), INTERVAL 30 DAY),
    NULL
) AS SoNgayQuaHan;


#Kiểm thử các trường hợp biên
#Test Case 09 – Chuyển tháng
SELECT FN_SoNgayQuaHan(
    '2026-11-30',
    '2026-12-01'
) AS SoNgayQuaHan;

#Test Case 10 – Chuyển năm
SELECT FN_SoNgayQuaHan(
    '2026-12-31',
    '2027-01-01'
) AS SoNgayQuaHan;

#Test Case 11 – Năm nhuận
SELECT FN_SoNgayQuaHan(
    '2028-02-28',
    '2028-03-01'
) AS SoNgayQuaHan;

#Test Case 12 – Hạn trả bằng NULL
SELECT FN_SoNgayQuaHan(
    NULL,
    '2026-12-20'
) AS SoNgayQuaHan;

#Test Case 13 – Cả hai tham số bằng NULL
SELECT FN_SoNgayQuaHan(
    NULL,
    NULL
) AS SoNgayQuaHan;


#Xây dựng truy vấn kiểm thử tự động
-- ==================================================
-- KIEM THU TU DONG FUNCTION FN_SoNgayQuaHan
-- ==================================================

WITH TestCases AS (

    SELECT
        'TC_FN_01' AS MaTest,
        'Tra truoc han' AS NoiDung,
        CAST('2026-12-15' AS DATE) AS HanTra,
        CAST('2026-12-10' AS DATE) AS NgayTra,
        0 AS KetQuaMongDoi

    UNION ALL
    SELECT 'TC_FN_02', 'Tra dung han',
        '2026-12-15', '2026-12-15', 0

    UNION ALL
    SELECT 'TC_FN_03', 'Qua han 1 ngay',
        '2026-12-15', '2026-12-16', 1

    UNION ALL
    SELECT 'TC_FN_04', 'Qua han 10 ngay',
        '2026-12-15', '2026-12-25', 10

    UNION ALL
    SELECT 'TC_FN_05', 'Chua tra, chua den han',
        DATE_ADD(CURDATE(), INTERVAL 7 DAY),
        NULL, 0

    UNION ALL
    SELECT 'TC_FN_06', 'Chua tra, den han hom nay',
        CURDATE(), NULL, 0

    UNION ALL
    SELECT 'TC_FN_07', 'Chua tra, qua han 1 ngay',
        DATE_SUB(CURDATE(), INTERVAL 1 DAY),
        NULL, 1

    UNION ALL
    SELECT 'TC_FN_08', 'Chua tra, qua han 30 ngay',
        DATE_SUB(CURDATE(), INTERVAL 30 DAY),
        NULL, 30

    UNION ALL
    SELECT 'TC_FN_09', 'Chuyen thang',
        '2026-11-30', '2026-12-01', 1

    UNION ALL
    SELECT 'TC_FN_10', 'Chuyen nam',
        '2026-12-31', '2027-01-01', 1

    UNION ALL
    SELECT 'TC_FN_11', 'Nam nhuan',
        '2028-02-28', '2028-03-01', 2

    UNION ALL
    SELECT 'TC_FN_12', 'Han tra NULL',
        NULL, '2026-12-20', NULL

    UNION ALL
    SELECT 'TC_FN_13', 'Ca hai tham so NULL',
        NULL, NULL, NULL

),

TestResults AS (

    SELECT
        MaTest,
        NoiDung,
        HanTra,
        NgayTra,
        KetQuaMongDoi,
        FN_SoNgayQuaHan(
            HanTra,
            NgayTra
        ) AS KetQuaThucTe
    FROM TestCases

)

SELECT
    MaTest,
    NoiDung,
    HanTra,
    NgayTra,
    KetQuaMongDoi,
    KetQuaThucTe,
    CASE
        WHEN KetQuaThucTe <=> KetQuaMongDoi
            THEN 'PASS'
        ELSE 'FAIL'
    END AS TrangThai
FROM TestResults
ORDER BY MaTest;

#Áp dụng Function vào dữ liệu thực tế
#Tính số ngày quá hạn của toàn bộ lượt mượn
SELECT
    ct.MaChiTiet,
    pm.MaPhieu,
    pm.MaDocGia,
    ct.MaCuonSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,
    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
ORDER BY ct.MaChiTiet;

#Áp dụng Function vào lịch sử mượn sách
SELECT
    ct.MaChiTiet,
    dg.MaDocGia,
    dg.HoTen,
    s.TenSach,
    cs.MaCuonSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,

    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan,

    CASE
        WHEN ct.NgayTra IS NULL
            AND pm.HanTra < CURDATE()
            THEN 'Dang muon qua han'

        WHEN ct.NgayTra IS NULL
            THEN 'Dang muon trong han'

        WHEN ct.NgayTra > pm.HanTra
            THEN 'Da tra qua han'

        ELSE 'Da tra dung han'
    END AS TrangThai

FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
INNER JOIN DOCGIA dg
    ON pm.MaDocGia = dg.MaDocGia
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
ORDER BY pm.NgayMuon DESC, ct.MaChiTiet;

#Thống kê tình trạng quá hạn theo độc giả
SELECT
    dg.MaDocGia,
    dg.HoTen,

    COUNT(ct.MaChiTiet) AS TongLuotMuon,

    SUM(
        CASE
            WHEN ct.NgayTra IS NULL
                AND pm.HanTra < CURDATE()
                THEN 1
            ELSE 0
        END
    ) AS SoCuonDangQuaHan,

    SUM(
        CASE
            WHEN ct.NgayTra > pm.HanTra
                THEN 1
            ELSE 0
        END
    ) AS SoLuotDaTraQuaHan,

    COALESCE(
        MAX(
            FN_SoNgayQuaHan(
                pm.HanTra,
                ct.NgayTra
            )
        ),
        0
    ) AS SoNgayQuaHanLonNhat

FROM DOCGIA dg
LEFT JOIN PHIEUMUON pm
    ON dg.MaDocGia = pm.MaDocGia
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
GROUP BY
    dg.MaDocGia,
    dg.HoTen
ORDER BY
    SoCuonDangQuaHan DESC,
    dg.MaDocGia;


#Tích hợp Function vào View VW_SachQuaHan

#Lưu kết quả View trước khi cập nhật
DROP TEMPORARY TABLE IF EXISTS TMP_ViewQuaHan_Truoc;

CREATE TEMPORARY TABLE TMP_ViewQuaHan_Truoc AS
SELECT *
FROM VW_SachQuaHan;

SELECT *
FROM TMP_ViewQuaHan_Truoc
ORDER BY MaCuonSach;

#Cập nhật View
-- ==================================================
-- CAP NHAT VIEW VW_SachQuaHan
-- Tai su dung Function FN_SoNgayQuaHan
-- ==================================================

CREATE OR REPLACE VIEW VW_SachQuaHan AS
SELECT
    pm.MaPhieu,
    dg.MaDocGia,
    dg.HoTen,
    dg.SoDienThoai,
    s.TenSach,
    cs.MaCuonSach,
    pm.HanTra,

    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan

FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
INNER JOIN DOCGIA dg
    ON pm.MaDocGia = dg.MaDocGia
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
WHERE ct.NgayTra IS NULL
    AND pm.HanTra < CURDATE();

#Đối chiếu kết quả trước và sau tích hợp
#So sánh số lượng bản ghi
SELECT
    (
        SELECT COUNT(*)
        FROM TMP_ViewQuaHan_Truoc
    ) AS SoDongTruoc,

    (
        SELECT COUNT(*)
        FROM VW_SachQuaHan
    ) AS SoDongSau;

#Kiểm tra bản ghi bị thiếu hoặc thay đổi
SELECT t.*
FROM TMP_ViewQuaHan_Truoc t
WHERE NOT EXISTS (
    SELECT 1
    FROM VW_SachQuaHan v
    WHERE v.MaPhieu = t.MaPhieu
        AND v.MaCuonSach = t.MaCuonSach
        AND v.MaDocGia <=> t.MaDocGia
        AND v.HoTen <=> t.HoTen
        AND v.SoDienThoai <=> t.SoDienThoai
        AND v.TenSach <=> t.TenSach
        AND v.HanTra <=> t.HanTra
        AND v.SoNgayQuaHan <=> t.SoNgayQuaHan
);

#Kiểm tra bản ghi mới không mong muốn
SELECT v.*
FROM VW_SachQuaHan v
WHERE NOT EXISTS (
    SELECT 1
    FROM TMP_ViewQuaHan_Truoc t
    WHERE t.MaPhieu = v.MaPhieu
        AND t.MaCuonSach = v.MaCuonSach
        AND t.MaDocGia <=> v.MaDocGia
        AND t.HoTen <=> v.HoTen
        AND t.SoDienThoai <=> v.SoDienThoai
        AND t.TenSach <=> v.TenSach
        AND t.HanTra <=> v.HanTra
        AND t.SoNgayQuaHan <=> v.SoNgayQuaHan
);

#Kiểm tra định nghĩa mới của View
SHOW CREATE VIEW VW_SachQuaHan;

#Kiểm tra kế hoạch thực thi
EXPLAIN
SELECT *
FROM VW_SachQuaHan;

EXPLAIN ANALYZE
SELECT *
FROM VW_SachQuaHan;

#Xóa bảng tạm
DROP TEMPORARY TABLE IF EXISTS TMP_ViewQuaHan_Truoc;



#Kiểm thử Function kết hợp với Transaction
#Kiểm thử tính nhất quán khi trả sách quá hạn
#Test Case 14 – Mô phỏng trả sách quá hạn
SELECT
    ct.MaChiTiet,
    ct.MaCuonSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.MaChiTiet = 'CT005';

SELECT *
FROM CUONSACH
WHERE MaCuonSach = 'CS010';


START TRANSACTION;


UPDATE CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
SET
    ct.NgayTra = DATE_ADD(
        pm.HanTra,
        INTERVAL 3 DAY
    ),
    ct.TinhTrangLucTra = 'Tot'
WHERE ct.MaChiTiet = 'CT005'
    AND ct.MaCuonSach = 'CS010'
    AND ct.NgayTra IS NULL
    AND DATE_ADD(
        pm.HanTra,
        INTERVAL 3 DAY
    ) <= CURDATE();

SELECT ROW_COUNT() AS SoDongCapNhat;

SELECT
    ct.MaChiTiet,
    pm.HanTra,
    ct.NgayTra,
    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.MaChiTiet = 'CT005';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_ThongKeLuotMuon
WHERE MaSach = 'S005';

ROLLBACK;

SELECT
    ct.MaChiTiet,
    pm.HanTra,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayQuaHan
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.MaChiTiet = 'CT005';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';


#Kiểm tra tổng thể cơ sở dữ liệu
#Kiểm tra số lượng các đối tượng SQL
SELECT
    'Tables' AS DoiTuong,
    COUNT(*) AS SoLuong
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_TYPE = 'BASE TABLE'

UNION ALL

SELECT
    'Views',
    COUNT(*)
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = DATABASE()

UNION ALL

SELECT
    'Functions',
    COUNT(*)
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'FUNCTION'

UNION ALL

SELECT
    'Triggers',
    COUNT(*)
FROM INFORMATION_SCHEMA.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()

UNION ALL

SELECT
    'Stored Procedures',
    COUNT(*)
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'PROCEDURE';

#Kiểm tra cấu trúc và ràng buộc
SELECT
    COUNT(*) AS TongSoThuocTinh
FROM INFORMATION_SCHEMA.COLUMNS c
INNER JOIN INFORMATION_SCHEMA.TABLES t
    ON c.TABLE_SCHEMA = t.TABLE_SCHEMA
    AND c.TABLE_NAME = t.TABLE_NAME
WHERE c.TABLE_SCHEMA = DATABASE()
    AND t.TABLE_TYPE = 'BASE TABLE';

SELECT
    CONSTRAINT_TYPE,
    COUNT(*) AS SoLuong
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = DATABASE()
GROUP BY CONSTRAINT_TYPE
ORDER BY CONSTRAINT_TYPE;

SELECT
    COUNT(
        DISTINCT TABLE_NAME, INDEX_NAME
    ) AS TongSoIndex
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = DATABASE();

SELECT 'DOCGIA' AS TenBang, COUNT(*) AS SoBanGhi
FROM DOCGIA

UNION ALL
SELECT 'NHANVIEN', COUNT(*) FROM NHANVIEN

UNION ALL
SELECT 'SACH', COUNT(*) FROM SACH

UNION ALL
SELECT 'CUONSACH', COUNT(*) FROM CUONSACH

UNION ALL
SELECT 'TACGIA', COUNT(*) FROM TACGIA

UNION ALL
SELECT 'THELOAI', COUNT(*) FROM THELOAI

UNION ALL
SELECT 'SACH_TACGIA', COUNT(*) FROM SACH_TACGIA

UNION ALL
SELECT 'PHIEUMUON', COUNT(*) FROM PHIEUMUON

UNION ALL
SELECT 'CHITIETMUON', COUNT(*) FROM CHITIETMUON

UNION ALL
SELECT 'TAIKHOAN', COUNT(*) FROM TAIKHOAN;