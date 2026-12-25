SELECT *
FROM CUONSACH
WHERE MaCuonSach IN (
    'CS001',
    'CS002',
    'CS003',
    'CS004',
    'CS010',
    'CS013'
);

SELECT
    ct.MaChiTiet,
    ct.MaPhieu,
    ct.MaCuonSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,
    ct.TinhTrangLucTra
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
WHERE ct.MaChiTiet IN (
    'CT001',
    'CT005',
    'CT006',
    'CT007'
);

#Kiểm thử
#TC_TRG_01 – Mượn sách hợp lệ
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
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
VALUES (
    'CTT001',
    'PMT001',
    'CS002',
    NULL,
    NULL
);

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';
SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS002';

ROLLBACK;
SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS002';

#7A.6.22. TC_TRG_02 đến TC_TRG_09 – Kiểm thử mượn sách không hợp lệ
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

#TC_TRG_02 – Mượn sách đang được mượn
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS001',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_03 – Mượn sách bị hư hỏng
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS003',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_04 – Mượn sách bị mất
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS013',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_05 – Cuốn sách không tồn tại
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS99999999',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_06 – Phiếu mượn không tồn tại
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PM99999999', 'CS002',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_07 – Chi tiết mượn mới đã có ngày trả
INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS002',
    CURDATE(), 'Tot'
);

ROLLBACK;

#TC_TRG_08 – Ngày mượn trước ngày nhập sách
UPDATE PHIEUMUON
SET
    NgayMuon = '2026-09-01',
    HanTra = '2026-09-15'
WHERE MaPhieu = 'PMT001';

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS002',
    NULL, NULL
);

ROLLBACK;

#TC_TRG_09 – Ngày mượn ở tương lai
UPDATE PHIEUMUON
SET
    NgayMuon = DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    HanTra = DATE_ADD(CURDATE(), INTERVAL 15 DAY)
WHERE MaPhieu = 'PMT001';

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS002',
    NULL, NULL
);

ROLLBACK;   

#7A.6.23. TC_TRG_10 – Ngày mượn chồng lấn lịch sử
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
    'DG001',
    'NV001',
    '2026-11-08',
    '2026-11-22'
);

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS004',
    NULL, NULL
);

ROLLBACK;

#XI. Kiểm thử Trigger trả sách
#7A.6.24. TC_TRG_11 – Trả sách hợp lệ, tình trạng tốt
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CT005';

SELECT *
FROM CUONSACH
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

ROLLBACK;

#7A.6.25. TC_TRG_12 – Trả sách hợp lệ, tình trạng hư hỏng
SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.MaCuonSach,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'HuHong'
WHERE MaChiTiet = 'CT005';

SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.MaCuonSach,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

ROLLBACK;

SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

#7A.6.26. TC_TRG_13 – Trả sách trước ngày mượn
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = '2026-11-19',
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.27. TC_TRG_14 – Ngày trả ở tương lai
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.28. TC_TRG_15 – Thiếu tình trạng lúc trả
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = NULL
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.29. TC_TRG_16 – Thiếu ngày trả
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = NULL,
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.30. TC_TRG_17 – Trả sách đã được trả
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT001';

ROLLBACK;

#7A.6.31. TC_TRG_18 – Thay đổi mã chi tiết mượn
START TRANSACTION;

UPDATE CHITIETMUON
SET MaChiTiet = 'CTT001'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.32. TC_TRG_19 – Thay đổi mã phiếu mượn
START TRANSACTION;

UPDATE CHITIETMUON
SET MaPhieu = 'PM001'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.33. TC_TRG_20 – Thay đổi mã cuốn sách
START TRANSACTION;

UPDATE CHITIETMUON
SET MaCuonSach = 'CS002'
WHERE MaChiTiet = 'CT005';

ROLLBACK;

#7A.6.34. TC_TRG_21 – Khôi phục lượt mượn đã hoàn thành
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = NULL,
    TinhTrangLucTra = NULL
WHERE MaChiTiet = 'CT001';

ROLLBACK;

#XII. Kiểm thử phối hợp Trigger, View và Function
#7A.6.35. TC_TRG_22 – Kiểm thử trả sách quá hạn
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = '2026-12-07',
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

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

#7A.6.36. TC_TRG_23 – Kiểm thử mượn lại sách vừa trả
START TRANSACTION;

-- Tra cuon sach CS010
UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'Tot'
WHERE MaChiTiet = 'CT005';

-- Tao phieu muon moi
INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
    'DG002',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

-- Muon lai cuon sach vua tra
INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES (
    'CTT001',
    'PMT001',
    'CS010',
    NULL,
    NULL
);

SELECT
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra
FROM CHITIETMUON
WHERE MaCuonSach = 'CS010';

ROLLBACK;

#7A.6.37. TC_TRG_24 – Ngăn mượn lại sách vừa trả trong tình trạng hư hỏng
START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'HuHong'
WHERE MaChiTiet = 'CT005';

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
    'DG002',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

#thử mượn lại
INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES (
    'CTT001',
    'PMT001',
    'CS010',
    NULL,
    NULL
);

ROLLBACK;


#XIII. Kiểm thử Transaction và tính nguyên tử
#7A.6.38. TC_TRG_25 – Phiếu mượn nhiều sách có một cuốn không hợp lệ
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS002',
    NULL, NULL
);

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT002', 'PMT001', 'CS003',
    NULL, NULL
);

SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

ROLLBACK;

SELECT
    (
        SELECT COUNT(*)
        FROM PHIEUMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoPhieuMuon,

    (
        SELECT COUNT(*)
        FROM CHITIETMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoChiTietMuon;

#7A.6.39. TC_TRG_26 – Kiểm thử COMMIT
USE QuanLyThuVienMini_Test;

SELECT DATABASE();

START TRANSACTION;

UPDATE CHITIETMUON
SET
    NgayTra = CURDATE(),
    TinhTrangLucTra = 'HuHong'
WHERE MaChiTiet = 'CT005';

COMMIT;

USE QuanLyThuVienMini_Test;

SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

#XIV. Kiểm thử xử lý đồng thời
#7A.6.40. TC_TRG_27 – Hai nhân viên cùng mượn một cuốn sách
SELECT CONNECTION_ID();

USE QuanLyThuVienMini_Test;

START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu, MaDocGia, MaNhanVien,
    NgayMuon, HanTra
)
VALUES
(
    'PMT001', 'DG001', 'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
),
(
    'PMT002', 'DG002', 'NV002',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY)
);

COMMIT;

START TRANSACTION;

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT001', 'PMT001', 'CS002',
    NULL, NULL
);


USE QuanLyThuVienMini_Test;

SET SESSION innodb_lock_wait_timeout = 30;

START TRANSACTION;

INSERT INTO CHITIETMUON (
    MaChiTiet, MaPhieu, MaCuonSach,
    NgayTra, TinhTrangLucTra
)
VALUES (
    'CTT002', 'PMT002', 'CS002',
    NULL, NULL
);


COMMIT;

ROLLBACK;

SELECT
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra
FROM CHITIETMUON
WHERE MaCuonSach = 'CS002'
    AND NgayTra IS NULL;

