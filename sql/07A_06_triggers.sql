SHOW TRIGGERS;
SHOW CREATE TABLE PHIEUMUON;

SHOW CREATE TABLE CHITIETMUON;

SHOW CREATE TABLE CUONSACH;
SELECT
    INDEX_NAME,
    NON_UNIQUE,
    COLUMN_NAME,
    EXPRESSION
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'chitietmuon'
ORDER BY INDEX_NAME, SEQ_IN_INDEX;
CASE
    WHEN NgayTra IS NULL THEN MaCuonSach
    ELSE NULL
END

#Kiểm tra tính hợp lệ của dữ liệu hiện tại
SELECT
    MaCuonSach,
    COUNT(*) AS SoLuotDangMuon
FROM CHITIETMUON
WHERE NgayTra IS NULL
GROUP BY MaCuonSach
HAVING COUNT(*) > 1;

#Kiểm tra 2 – Sách hư hỏng hoặc bị mất đang được mượn
SELECT
    ct.MaChiTiet,
    ct.MaCuonSach,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.NgayTra IS NULL
    AND cs.TinhTrangVatLy <> 'Tot';
    
#Kiểm tra 3 – Ngày mượn không hợp lệ
SELECT
    ct.MaChiTiet,
    pm.NgayMuon,
    cs.NgayNhap
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE pm.NgayMuon < cs.NgayNhap
    OR pm.NgayMuon > CURDATE();

#Kiểm tra 4 – Ngày trả không hợp lệ
SELECT
    ct.MaChiTiet,
    pm.NgayMuon,
    ct.NgayTra
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.NgayTra IS NOT NULL
    AND (
        ct.NgayTra < pm.NgayMuon
        OR ct.NgayTra > CURDATE()
    );

#Kiểm tra 5 – Thông tin trả sách không đồng nhất
SELECT *
FROM CHITIETMUON
WHERE
    (
        NgayTra IS NULL
        AND TinhTrangLucTra IS NOT NULL
    )
    OR
    (
        NgayTra IS NOT NULL
        AND TinhTrangLucTra IS NULL
    );

#Kiểm tra 6 – Lịch sử mượn có khoảng thời gian chồng lấn
SELECT
    a.MaCuonSach,
    a.MaChiTiet AS LuotMuon1,
    b.MaChiTiet AS LuotMuon2,
    pa.NgayMuon AS NgayMuon1,
    a.NgayTra AS NgayTra1,
    pb.NgayMuon AS NgayMuon2,
    b.NgayTra AS NgayTra2
FROM CHITIETMUON a
INNER JOIN CHITIETMUON b
    ON a.MaCuonSach = b.MaCuonSach
    AND a.MaChiTiet < b.MaChiTiet
INNER JOIN PHIEUMUON pa
    ON a.MaPhieu = pa.MaPhieu
INNER JOIN PHIEUMUON pb
    ON b.MaPhieu = pb.MaPhieu
WHERE pa.NgayMuon <
        COALESCE(b.NgayTra, '9999-12-31')
    AND pb.NgayMuon <
        COALESCE(a.NgayTra, '9999-12-31');


#Xây dựng Trigger TRG_KiemTraMuonSach
-- ==================================================
-- TRIGGER 01: TRG_KiemTraMuonSach
-- Kiem tra dieu kien cho muon sach
-- ==================================================

DELIMITER $$

CREATE TRIGGER TRG_KiemTraMuonSach
BEFORE INSERT ON CHITIETMUON
FOR EACH ROW
BEGIN

    DECLARE v_NgayMuon DATE DEFAULT NULL;
    DECLARE v_NgayNhap DATE DEFAULT NULL;
    DECLARE v_TinhTrangVatLy VARCHAR(20) DEFAULT NULL;
    DECLARE v_SoLuotDangMuon INT DEFAULT 0;
    DECLARE v_SoLuotChongLan INT DEFAULT 0;

    -- 1. Chi tiet muon moi chua duoc tra
    IF NEW.NgayTra IS NOT NULL
        OR NEW.TinhTrangLucTra IS NOT NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON01: Chi tiet muon moi phai chua tra';

    END IF;

    -- 2. Kiem tra phieu muon
    SELECT NgayMuon
    INTO v_NgayMuon
    FROM PHIEUMUON
    WHERE MaPhieu = NEW.MaPhieu
    FOR SHARE;

    IF v_NgayMuon IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON02: Phieu muon khong ton tai';

    END IF;

    -- 3. Kiem tra ngay muon
    IF v_NgayMuon > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON03: Ngay muon khong duoc o tuong lai';

    END IF;

    -- 4. Kiem tra va khoa ban ghi cuon sach
    SELECT
        NgayNhap,
        TinhTrangVatLy
    INTO
        v_NgayNhap,
        v_TinhTrangVatLy
    FROM CUONSACH
    WHERE MaCuonSach = NEW.MaCuonSach
    FOR UPDATE;

    IF v_NgayNhap IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON04: Cuon sach khong ton tai';

    END IF;

    -- 5. Kiem tra tinh trang vat ly
    IF v_TinhTrangVatLy <> 'Tot' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON05: Cuon sach bi hu hong hoac bi mat';

    END IF;

    -- 6. Kiem tra ngay nhap sach
    IF v_NgayMuon < v_NgayNhap THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON06: Ngay muon truoc ngay nhap sach';

    END IF;

    -- 7. Kiem tra luot muon dang hoat dong
    SELECT COUNT(*)
    INTO v_SoLuotDangMuon
    FROM CHITIETMUON
    WHERE MaCuonSach = NEW.MaCuonSach
        AND NgayTra IS NULL;

    IF v_SoLuotDangMuon > 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON07: Cuon sach dang duoc muon';

    END IF;

    -- 8. Kiem tra lich su muon chong lan
    SELECT COUNT(*)
    INTO v_SoLuotChongLan
    FROM CHITIETMUON
    WHERE MaCuonSach = NEW.MaCuonSach
        AND NgayTra IS NOT NULL
        AND NgayTra > v_NgayMuon;

    IF v_SoLuotChongLan > 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'MUON08: Ngay muon chong lan lich su muon';

    END IF;

END$$

DELIMITER ;

#Xây dựng Trigger TRG_KiemTraTraSach
-- ==================================================
-- TRIGGER 02: TRG_KiemTraTraSach
-- Kiem tra tinh hop le cua viec tra sach
-- ==================================================

DELIMITER $$

CREATE TRIGGER TRG_KiemTraTraSach
BEFORE UPDATE ON CHITIETMUON
FOR EACH ROW
BEGIN

    DECLARE v_NgayMuon DATE DEFAULT NULL;

    -- 1. Bao ve thong tin dinh danh
    IF NOT (NEW.MaChiTiet <=> OLD.MaChiTiet)
        OR NOT (NEW.MaPhieu <=> OLD.MaPhieu)
        OR NOT (NEW.MaCuonSach <=> OLD.MaCuonSach) THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA01: Khong duoc thay doi dinh danh luot muon';

    END IF;

    -- 2. Khong cho phep tra sach nhieu lan
    IF OLD.NgayTra IS NOT NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA02: Luot muon da duoc hoan thanh';

    END IF;

    -- 3. Ngay tra bat buoc
    IF NEW.NgayTra IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA03: Ngay tra khong duoc de trong';

    END IF;

    -- 4. Kiem tra tinh trang luc tra
    IF NEW.TinhTrangLucTra IS NULL
        OR NEW.TinhTrangLucTra NOT IN ('Tot', 'HuHong') THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA04: Tinh trang luc tra khong hop le';

    END IF;

    -- 5. Lay ngay muon
    SELECT NgayMuon
    INTO v_NgayMuon
    FROM PHIEUMUON
    WHERE MaPhieu = OLD.MaPhieu
    FOR SHARE;

    IF v_NgayMuon IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA05: Khong tim thay thong tin phieu muon';

    END IF;

    -- 6. Ngay tra khong duoc truoc ngay muon
    IF NEW.NgayTra < v_NgayMuon THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA06: Ngay tra khong duoc truoc ngay muon';

    END IF;

    -- 7. Ngay tra khong duoc o tuong lai
    IF NEW.NgayTra > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TRA07: Ngay tra khong duoc o tuong lai';

    END IF;

END$$

DELIMITER ;

#Xây dựng Trigger TRG_CapNhatTinhTrangSach
-- ==================================================
-- TRIGGER 03: TRG_CapNhatTinhTrangSach
-- Tu dong cap nhat tinh trang vat ly khi tra sach
-- ==================================================

DELIMITER $$

CREATE TRIGGER TRG_CapNhatTinhTrangSach
AFTER UPDATE ON CHITIETMUON
FOR EACH ROW
BEGIN

    IF OLD.NgayTra IS NULL
        AND NEW.NgayTra IS NOT NULL THEN

        UPDATE CUONSACH
        SET TinhTrangVatLy = NEW.TinhTrangLucTra
        WHERE MaCuonSach = NEW.MaCuonSach;

    END IF;

END$$

DELIMITER ;





#Kiểm tra các trigger vừa tạo
SHOW TRIGGERS;
SELECT
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING,
    ACTION_ORIENTATION
FROM INFORMATION_SCHEMA.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
ORDER BY
    EVENT_MANIPULATION,
    ACTION_TIMING;

SHOW CREATE TRIGGER TRG_KiemTraMuonSach;

SHOW CREATE TRIGGER TRG_KiemTraTraSach;

SHOW CREATE TRIGGER TRG_CapNhatTinhTrangSach;

