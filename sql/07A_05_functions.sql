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

























#FUCNTION BỔ SUNG
USE QuanLyThuVienMini_Test;

-- ==================================================
-- 7A.9A.2 - XAY DUNG 5 FUNCTION BO SUNG
-- Function 01: FN_TrangThaiCuonSach
-- ==================================================

DROP FUNCTION IF EXISTS FN_TrangThaiCuonSach;

DELIMITER $$

CREATE FUNCTION FN_TrangThaiCuonSach(
    p_MaCuonSach VARCHAR(10)
)
RETURNS VARCHAR(20)
NOT DETERMINISTIC
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaCuonSach VARCHAR(10);
    DECLARE v_TinhTrangVatLy VARCHAR(10);

    -- 1. Chuan hoa ma cuon sach
    SET v_MaCuonSach =
        UPPER(TRIM(COALESCE(p_MaCuonSach, '')));

    -- 2. Kiem tra dau vao
    IF v_MaCuonSach = '' THEN
        RETURN NULL;
    END IF;

    -- 3. Lay tinh trang vat ly
    SELECT MAX(cs.TinhTrangVatLy)
    INTO v_TinhTrangVatLy
    FROM CUONSACH cs
    WHERE cs.MaCuonSach = v_MaCuonSach;

    -- 4. Kiem tra cuon sach ton tai
    IF v_TinhTrangVatLy IS NULL THEN
        RETURN NULL;
    END IF;

    -- 5. Kiem tra sach dang muon
    IF EXISTS (
        SELECT 1
        FROM CHITIETMUON ct
        WHERE ct.MaCuonSach = v_MaCuonSach
          AND ct.NgayTra IS NULL
    ) THEN
        RETURN 'DangMuon';
    END IF;

    -- 6. Xac dinh trang thai con lai
    RETURN CASE v_TinhTrangVatLy
        WHEN 'Tot' THEN 'CoSan'
        WHEN 'HuHong' THEN 'HuHong'
        WHEN 'Mat' THEN 'Mat'
        ELSE NULL
    END;
END$$

DELIMITER ;



SELECT
    MaCuonSach,
    MaSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach) AS TrangThai
FROM CUONSACH
ORDER BY MaCuonSach;




-- ==================================================
-- Function 02: FN_TrangThaiPhieuMuon
-- ==================================================

DROP FUNCTION IF EXISTS FN_TrangThaiPhieuMuon;

DELIMITER $$

CREATE FUNCTION FN_TrangThaiPhieuMuon(
    p_MaPhieu VARCHAR(10)
)
RETURNS VARCHAR(20)
NOT DETERMINISTIC
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaPhieu VARCHAR(10);
    DECLARE v_HanTra DATE;
    DECLARE v_TongSoCuon INT DEFAULT 0;
    DECLARE v_SoCuonDaTra INT DEFAULT 0;

    -- 1. Chuan hoa dau vao
    SET v_MaPhieu =
        UPPER(TRIM(COALESCE(p_MaPhieu, '')));

    IF v_MaPhieu = '' THEN
        RETURN NULL;
    END IF;

    -- 2. Lay thong tin phieu muon
    SELECT
        MAX(pm.HanTra),
        COUNT(ct.MaChiTiet),
        COUNT(ct.NgayTra)
    INTO
        v_HanTra,
        v_TongSoCuon,
        v_SoCuonDaTra
    FROM PHIEUMUON pm
    LEFT JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu
    WHERE pm.MaPhieu = v_MaPhieu;

    -- 3. Kiem tra phieu ton tai
    IF v_HanTra IS NULL THEN
        RETURN NULL;
    END IF;

    -- 4. Xac dinh trang thai theo thu tu uu tien
    IF v_TongSoCuon = 0 THEN
        RETURN 'ChuaCoChiTiet';

    ELSEIF v_SoCuonDaTra = v_TongSoCuon THEN
        RETURN 'DaTra';

    ELSEIF v_HanTra < CURDATE() THEN
        RETURN 'QuaHan';

    ELSEIF v_SoCuonDaTra > 0 THEN
        RETURN 'TraMotPhan';

    ELSE
        RETURN 'DangMuon';
    END IF;
END$$

DELIMITER ;


SELECT
    pm.MaPhieu,
    pm.NgayMuon,
    pm.HanTra,
    FN_TrangThaiPhieuMuon(pm.MaPhieu)
        AS TrangThaiPhieu
FROM PHIEUMUON pm
ORDER BY pm.MaPhieu;



-- ==================================================
-- Function 03: FN_SoSachDangMuon
-- ==================================================

DROP FUNCTION IF EXISTS FN_SoSachDangMuon;

DELIMITER $$

CREATE FUNCTION FN_SoSachDangMuon(
    p_MaDocGia VARCHAR(10)
)
RETURNS INT
NOT DETERMINISTIC
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_SoSachDangMuon INT DEFAULT 0;

    -- 1. Chuan hoa ma doc gia
    SET v_MaDocGia =
        UPPER(TRIM(COALESCE(p_MaDocGia, '')));

    IF v_MaDocGia = '' THEN
        RETURN NULL;
    END IF;

    -- 2. Kiem tra doc gia ton tai
    IF NOT EXISTS (
        SELECT 1
        FROM DOCGIA dg
        WHERE dg.MaDocGia = v_MaDocGia
    ) THEN
        RETURN NULL;
    END IF;

    -- 3. Dem so cuon sach chua tra
    SELECT COUNT(*)
    INTO v_SoSachDangMuon
    FROM PHIEUMUON pm
    INNER JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu
    WHERE pm.MaDocGia = v_MaDocGia
      AND ct.NgayTra IS NULL;

    RETURN v_SoSachDangMuon;
END$$

DELIMITER ;

SELECT
    MaDocGia,
    HoTen,
    FN_SoSachDangMuon(MaDocGia)
        AS SoSachDangMuon
FROM DOCGIA
ORDER BY MaDocGia;



-- ==================================================
-- Function 04: FN_SoSachQuaHan
-- ==================================================

DROP FUNCTION IF EXISTS FN_SoSachQuaHan;

DELIMITER $$

CREATE FUNCTION FN_SoSachQuaHan(
    p_MaDocGia VARCHAR(10)
)
RETURNS INT
NOT DETERMINISTIC
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_SoSachQuaHan INT DEFAULT 0;

    -- 1. Chuan hoa dau vao
    SET v_MaDocGia =
        UPPER(TRIM(COALESCE(p_MaDocGia, '')));

    IF v_MaDocGia = '' THEN
        RETURN NULL;
    END IF;

    -- 2. Kiem tra doc gia ton tai
    IF NOT EXISTS (
        SELECT 1
        FROM DOCGIA dg
        WHERE dg.MaDocGia = v_MaDocGia
    ) THEN
        RETURN NULL;
    END IF;

    -- 3. Dem so cuon sach dang qua han
    SELECT COUNT(*)
    INTO v_SoSachQuaHan
    FROM PHIEUMUON pm
    INNER JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu
    WHERE pm.MaDocGia = v_MaDocGia
      AND ct.NgayTra IS NULL
      AND pm.HanTra < CURDATE();

    RETURN v_SoSachQuaHan;
END$$

DELIMITER ;


SELECT
    MaDocGia,
    HoTen,
    FN_SoSachDangMuon(MaDocGia)
        AS SoSachDangMuon,
    FN_SoSachQuaHan(MaDocGia)
        AS SoSachQuaHan
FROM DOCGIA
ORDER BY MaDocGia;



-- ==================================================
-- Function 05: FN_SoCuonSachCoSan
-- ==================================================

DROP FUNCTION IF EXISTS FN_SoCuonSachCoSan;

DELIMITER $$

CREATE FUNCTION FN_SoCuonSachCoSan(
    p_MaSach VARCHAR(10)
)
RETURNS INT
NOT DETERMINISTIC
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaSach VARCHAR(10);
    DECLARE v_SoCuonCoSan INT DEFAULT 0;

    -- 1. Chuan hoa ma dau sach
    SET v_MaSach =
        UPPER(TRIM(COALESCE(p_MaSach, '')));

    IF v_MaSach = '' THEN
        RETURN NULL;
    END IF;

    -- 2. Kiem tra dau sach ton tai
    IF NOT EXISTS (
        SELECT 1
        FROM SACH s
        WHERE s.MaSach = v_MaSach
    ) THEN
        RETURN NULL;
    END IF;

    -- 3. Dem so cuon co san tu View
    SELECT COUNT(*)
    INTO v_SoCuonCoSan
    FROM VW_SachCoSan vw
    WHERE vw.MaSach = v_MaSach;

    RETURN v_SoCuonCoSan;
END$$

DELIMITER ;



SELECT
    s.MaSach,
    s.TenSach,
    (
        SELECT COUNT(*)
        FROM CUONSACH cs
        WHERE cs.MaSach = s.MaSach
    ) AS TongSoCuon,
    FN_SoCuonSachCoSan(s.MaSach)
        AS SoCuonCoSan
FROM SACH s
ORDER BY s.MaSach;






#Nhóm A – Kiểm thử FN_TrangThaiCuonSach
-- TC_FNX_01: Sach dang muon
SELECT 'TC_FNX_01' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('CS001')
            = 'DangMuon',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_02: Sach co san
SELECT 'TC_FNX_02' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('CS002')
            = 'CoSan',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_03: Sach hu hong
SELECT 'TC_FNX_03' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('CS003')
            = 'HuHong',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_04: Sach bi mat
SELECT 'TC_FNX_04' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('CS013')
            = 'Mat',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_05: Ma khong ton tai
SELECT 'TC_FNX_05' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('ZZ_NO_CS')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_06: Dau vao NULL
SELECT 'TC_FNX_06' AS TestCase,
    IF(
        FN_TrangThaiCuonSach(NULL)
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_07: Chuoi rong
SELECT 'TC_FNX_07' AS TestCase,
    IF(
        FN_TrangThaiCuonSach('')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_08: Chuan hoa ma
SELECT 'TC_FNX_08' AS TestCase,
    IF(
        FN_TrangThaiCuonSach(' cs002 ')
            = 'CoSan',
        'PASS', 'FAIL'
    ) AS KetQua;



#Nhóm B – Kiểm thử FN_TrangThaiPhieuMuon
-- TC_FNX_09: Phieu da tra het
SELECT 'TC_FNX_09' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PM001')
            = 'DaTra',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_10: Phieu da tra het, du da qua han
SELECT 'TC_FNX_10' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PM002')
            = 'DaTra',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_11: Phieu chua tra va qua han
SELECT 'TC_FNX_11' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PM003')
            = 'QuaHan',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_12: Phieu tra mot phan va qua han
SELECT 'TC_FNX_12' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PM004')
            = 'QuaHan',
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_13: Ma khong ton tai
SELECT 'TC_FNX_13' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('ZZ_NO_PM')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_14: NULL va chuoi rong
SELECT 'TC_FNX_14' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon(NULL) IS NULL
        AND FN_TrangThaiPhieuMuon('') IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_15: Chuan hoa ma
SELECT 'TC_FNX_15' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon(' pm001 ')
            = 'DaTra',
        'PASS', 'FAIL'
    ) AS KetQua;


#Nhóm C – Kiểm thử FN_SoSachDangMuon
-- TC_FNX_16: Doc gia dang muon 1 cuon
SELECT 'TC_FNX_16' AS TestCase,
    IF(
        FN_SoSachDangMuon('DG001') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_17: Doc gia da tra het
SELECT 'TC_FNX_17' AS TestCase,
    IF(
        FN_SoSachDangMuon('DG002') = 0,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_18: Doc gia dang muon nhieu cuon
SELECT 'TC_FNX_18' AS TestCase,
    IF(
        FN_SoSachDangMuon('DG003') = 2,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_19: Doc gia chua tung muon
SELECT 'TC_FNX_19' AS TestCase,
    IF(
        FN_SoSachDangMuon('DG005') = 0,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_20: Ma khong ton tai
SELECT 'TC_FNX_20' AS TestCase,
    IF(
        FN_SoSachDangMuon('ZZ_NO_DG')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_21: NULL va chuoi rong
SELECT 'TC_FNX_21' AS TestCase,
    IF(
        FN_SoSachDangMuon(NULL) IS NULL
        AND FN_SoSachDangMuon('') IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_22: Chuan hoa ma
SELECT 'TC_FNX_22' AS TestCase,
    IF(
        FN_SoSachDangMuon(' dg001 ') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;


#Nhóm D – Kiểm thử FN_SoSachQuaHan
-- TC_FNX_23: Doc gia co 1 cuon qua han
SELECT 'TC_FNX_23' AS TestCase,
    IF(
        FN_SoSachQuaHan('DG001') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_24: Doc gia da tra het
SELECT 'TC_FNX_24' AS TestCase,
    IF(
        FN_SoSachQuaHan('DG002') = 0,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_25: Doc gia co nhieu cuon qua han
SELECT 'TC_FNX_25' AS TestCase,
    IF(
        FN_SoSachQuaHan('DG003') = 2,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_26: Doc gia chua tung muon
SELECT 'TC_FNX_26' AS TestCase,
    IF(
        FN_SoSachQuaHan('DG005') = 0,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_27: Ma khong ton tai
SELECT 'TC_FNX_27' AS TestCase,
    IF(
        FN_SoSachQuaHan('ZZ_NO_DG')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_28: NULL va chuoi rong
SELECT 'TC_FNX_28' AS TestCase,
    IF(
        FN_SoSachQuaHan(NULL) IS NULL
        AND FN_SoSachQuaHan('') IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_29: Chuan hoa ma
SELECT 'TC_FNX_29' AS TestCase,
    IF(
        FN_SoSachQuaHan(' dg001 ') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;

#Nhóm E – Kiểm thử FN_SoCuonSachCoSan
-- TC_FNX_30: Dau sach co 1 cuon co san
SELECT 'TC_FNX_30' AS TestCase,
    IF(
        FN_SoCuonSachCoSan('S001') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_31: Dau sach co nhieu cuon co san
SELECT 'TC_FNX_31' AS TestCase,
    IF(
        FN_SoCuonSachCoSan('S002') = 2,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_32: Khong co cuon co san
SELECT 'TC_FNX_32' AS TestCase,
    IF(
        FN_SoCuonSachCoSan('S006') = 0,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_33: Ma khong ton tai
SELECT 'TC_FNX_33' AS TestCase,
    IF(
        FN_SoCuonSachCoSan('ZZ_NO_S')
            IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_34: Dau vao NULL
SELECT 'TC_FNX_34' AS TestCase,
    IF(
        FN_SoCuonSachCoSan(NULL) IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_35: Chuoi rong va khoang trang
SELECT 'TC_FNX_35' AS TestCase,
    IF(
        FN_SoCuonSachCoSan('') IS NULL
        AND FN_SoCuonSachCoSan('   ') IS NULL,
        'PASS', 'FAIL'
    ) AS KetQua;

-- TC_FNX_36: Chuan hoa ma
SELECT 'TC_FNX_36' AS TestCase,
    IF(
        FN_SoCuonSachCoSan(' s001 ') = 1,
        'PASS', 'FAIL'
    ) AS KetQua;

#TC_FNX_37 – Đối chiếu trạng thái toàn bộ cuốn sách
WITH TrangThaiThucTe AS (
    SELECT
        cs.MaCuonSach,
        CASE
            WHEN EXISTS (
                SELECT 1
                FROM CHITIETMUON ct
                WHERE ct.MaCuonSach = cs.MaCuonSach
                  AND ct.NgayTra IS NULL
            ) THEN 'DangMuon'
            WHEN cs.TinhTrangVatLy = 'Tot'
                THEN 'CoSan'
            WHEN cs.TinhTrangVatLy = 'HuHong'
                THEN 'HuHong'
            WHEN cs.TinhTrangVatLy = 'Mat'
                THEN 'Mat'
            ELSE NULL
        END AS TrangThaiSQL
    FROM CUONSACH cs
)
SELECT
    MaCuonSach,
    TrangThaiSQL,
    FN_TrangThaiCuonSach(MaCuonSach)
        AS TrangThaiFunction
FROM TrangThaiThucTe
WHERE NOT (
    TrangThaiSQL <=>
    FN_TrangThaiCuonSach(MaCuonSach)
);

#TC_FNX_38 – Đối chiếu trạng thái toàn bộ phiếu mượn
WITH ThongKePhieu AS (
    SELECT
        pm.MaPhieu,
        pm.HanTra,
        COUNT(ct.MaChiTiet) AS TongSoCuon,
        COUNT(ct.NgayTra) AS SoCuonDaTra
    FROM PHIEUMUON pm
    LEFT JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu
    GROUP BY pm.MaPhieu, pm.HanTra
),
TrangThaiThucTe AS (
    SELECT
        MaPhieu,
        CASE
            WHEN TongSoCuon = 0
                THEN 'ChuaCoChiTiet'
            WHEN TongSoCuon = SoCuonDaTra
                THEN 'DaTra'
            WHEN HanTra < CURDATE()
                THEN 'QuaHan'
            WHEN SoCuonDaTra > 0
                THEN 'TraMotPhan'
            ELSE 'DangMuon'
        END AS TrangThaiSQL
    FROM ThongKePhieu
)
SELECT
    MaPhieu,
    TrangThaiSQL,
    FN_TrangThaiPhieuMuon(MaPhieu)
        AS TrangThaiFunction
FROM TrangThaiThucTe
WHERE NOT (
    TrangThaiSQL <=>
    FN_TrangThaiPhieuMuon(MaPhieu)
);

#TC_FNX_39 – Đối chiếu số sách đang mượn và quá hạn
WITH ThongKeDocGia AS (
    SELECT
        dg.MaDocGia,
        SUM(
            CASE
                WHEN ct.MaChiTiet IS NOT NULL
                 AND ct.NgayTra IS NULL
                THEN 1 ELSE 0
            END
        ) AS DangMuonSQL,
        SUM(
            CASE
                WHEN ct.MaChiTiet IS NOT NULL
                 AND ct.NgayTra IS NULL
                 AND pm.HanTra < CURDATE()
                THEN 1 ELSE 0
            END
        ) AS QuaHanSQL
    FROM DOCGIA dg
    LEFT JOIN PHIEUMUON pm
        ON dg.MaDocGia = pm.MaDocGia
    LEFT JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu
    GROUP BY dg.MaDocGia
)
SELECT
    MaDocGia,
    DangMuonSQL,
    FN_SoSachDangMuon(MaDocGia)
        AS DangMuonFunction,
    QuaHanSQL,
    FN_SoSachQuaHan(MaDocGia)
        AS QuaHanFunction
FROM ThongKeDocGia
WHERE NOT (
    DangMuonSQL <=> FN_SoSachDangMuon(MaDocGia)
)
OR NOT (
    QuaHanSQL <=> FN_SoSachQuaHan(MaDocGia)
);

#TC_FNX_40 – Đối chiếu số cuốn có sẵn
WITH ThongKeCoSan AS (
    SELECT
        s.MaSach,
        (
            SELECT COUNT(*)
            FROM CUONSACH cs
            WHERE cs.MaSach = s.MaSach
              AND cs.TinhTrangVatLy = 'Tot'
              AND NOT EXISTS (
                  SELECT 1
                  FROM CHITIETMUON ct
                  WHERE ct.MaCuonSach = cs.MaCuonSach
                    AND ct.NgayTra IS NULL
              )
        ) AS SoCuonCoSanSQL
    FROM SACH s
)
SELECT
    MaSach,
    SoCuonCoSanSQL,
    FN_SoCuonSachCoSan(MaSach)
        AS SoCuonCoSanFunction
FROM ThongKeCoSan
WHERE NOT (
    SoCuonCoSanSQL <=>
    FN_SoCuonSachCoSan(MaSach)
);

#TC_FNX_41 – Kiểm tra tính nhất quán nghiệp vụ
SELECT
    MaDocGia,
    FN_SoSachDangMuon(MaDocGia)
        AS SoSachDangMuon,
    FN_SoSachQuaHan(MaDocGia)
        AS SoSachQuaHan
FROM DOCGIA
WHERE FN_SoSachQuaHan(MaDocGia)
        > FN_SoSachDangMuon(MaDocGia)
   OR FN_SoSachQuaHan(MaDocGia) < 0
   OR FN_SoSachDangMuon(MaDocGia) < 0
   OR FN_SoSachQuaHan(MaDocGia) IS NULL
   OR FN_SoSachDangMuon(MaDocGia) IS NULL;





#TC_FNX_43 – Kiểm thử phiếu đang mượn và trả một phần
SET @BeforeBorrow =
    FN_SoSachDangMuon('DG001');

SET @BeforeOverdue =
    FN_SoSachQuaHan('DG001');

SET @BeforeAvailableS001 =
    FN_SoCuonSachCoSan('S001');

SET @BeforeAvailableS002 =
    FN_SoCuonSachCoSan('S002');

START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMF001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES
    ('CTF001', 'PMF001', 'CS002', NULL, NULL),
    ('CTF002', 'PMF001', 'CS004', NULL, NULL);

SELECT
    'TC_FNX_43A' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF001')
            = 'DangMuon'
        AND FN_TrangThaiCuonSach('CS002')
            = 'DangMuon'
        AND FN_TrangThaiCuonSach('CS004')
            = 'DangMuon'
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow + 2
        AND FN_SoSachQuaHan('DG001')
            = @BeforeOverdue
        AND FN_SoCuonSachCoSan('S001')
            = @BeforeAvailableS001 - 1
        AND FN_SoCuonSachCoSan('S002')
            = @BeforeAvailableS002 - 1,
        'PASS', 'FAIL'
    ) AS KetQua;


UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CTF001';

SELECT
    'TC_FNX_43B' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF001')
            = 'TraMotPhan'
        AND FN_TrangThaiCuonSach('CS002')
            = 'CoSan'
        AND FN_TrangThaiCuonSach('CS004')
            = 'DangMuon'
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow + 1
        AND FN_SoCuonSachCoSan('S001')
            = @BeforeAvailableS001,
        'PASS', 'FAIL'
    ) AS KetQua;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'HuHong'
WHERE MaChiTiet = 'CTF002';

SELECT
    'TC_FNX_43C' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF001')
            = 'DaTra'
        AND FN_TrangThaiCuonSach('CS004')
            = 'HuHong'
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow
        AND FN_SoCuonSachCoSan('S002')
            = @BeforeAvailableS002 - 1,
        'PASS', 'FAIL'
    ) AS KetQua;

SELECT
    MaCuonSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach)
        AS TrangThai
FROM CUONSACH
WHERE MaCuonSach IN ('CS002', 'CS004');

ROLLBACK;

SELECT
    'TC_FNX_43D' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF001') IS NULL
        AND FN_TrangThaiCuonSach('CS002')
            = 'CoSan'
        AND FN_TrangThaiCuonSach('CS004')
            = 'CoSan'
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow
        AND FN_SoSachQuaHan('DG001')
            = @BeforeOverdue
        AND FN_SoCuonSachCoSan('S001')
            = @BeforeAvailableS001
        AND FN_SoCuonSachCoSan('S002')
            = @BeforeAvailableS002,
        'PASS', 'FAIL'
    ) AS KetQua;


#TC_FNX_44 – Kiểm thử đúng ngày đến hạn
SET @BeforeOverdue =
    FN_SoSachQuaHan('DG001');

SET @BeforeBorrow =
    FN_SoSachDangMuon('DG001');

START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMF002',
    'DG001',
    'NV001',
    CURDATE(),
    CURDATE()
);

INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES (
    'CTF003',
    'PMF002',
    'CS006',
    NULL,
    NULL
);

SELECT
    'TC_FNX_44' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF002')
            = 'DangMuon'
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow + 1
        AND FN_SoSachQuaHan('DG001')
            = @BeforeOverdue,
        'PASS', 'FAIL'
    ) AS KetQua;

ROLLBACK;


#TC_FNX_45 – Kiểm thử chuyển sang quá hạn và trả trễ
SET @BeforeOverdue =
    FN_SoSachQuaHan('DG001');

SET @BeforeBorrow =
    FN_SoSachDangMuon('DG001');

START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMF002',
    'DG001',
    'NV001',
    DATE_SUB(CURDATE(), INTERVAL 7 DAY),
    DATE_SUB(CURDATE(), INTERVAL 1 DAY)
);

INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES (
    'CTF003',
    'PMF002',
    'CS002',
    NULL,
    NULL
);


SELECT
    'TC_FNX_45A' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF002')
            = 'QuaHan'
        AND FN_SoSachQuaHan('DG001')
            = @BeforeOverdue + 1
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow + 1,
        'PASS', 'FAIL'
    ) AS KetQua;


UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CTF003';


SELECT
    'TC_FNX_45B' AS TestCase,
    IF(
        FN_TrangThaiPhieuMuon('PMF002')
            = 'DaTra'
        AND FN_SoSachQuaHan('DG001')
            = @BeforeOverdue
        AND FN_SoSachDangMuon('DG001')
            = @BeforeBorrow,
        'PASS', 'FAIL'
    ) AS KetQua;

SELECT
    FN_SoNgayQuaHan(
        pm.HanTra,
        ct.NgayTra
    ) AS SoNgayTraTre
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE ct.MaChiTiet = 'CTF003';


ROLLBACK;