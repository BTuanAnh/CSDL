#Xây dựng SP_TimKiemSach
-- ==================================================
-- DU AN: QUAN LY THU VIEN MINI
-- BUOC 7A.7: XAY DUNG STORED PROCEDURE
-- DBMS: MySQL 8.0.43
-- ==================================================

-- PROCEDURE 01: SP_TimKiemSach

DELIMITER $$

CREATE PROCEDURE SP_TimKiemSach (
    IN p_TuKhoa VARCHAR(255)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_TuKhoa VARCHAR(255);

    SET v_TuKhoa = TRIM(
        COALESCE(p_TuKhoa, '')
    );

    SELECT
        s.MaSach,
        s.TenSach,
        s.ISBN,
        s.NamXuatBan,
        s.NhaXuatBan,
        s.LanTaiBan,
        tl.TenTheLoai,

        (
            SELECT GROUP_CONCAT(
                tg.TenTacGia
                ORDER BY tg.TenTacGia
                SEPARATOR ', '
            )
            FROM SACH_TACGIA stg
            INNER JOIN TACGIA tg
                ON stg.MaTacGia = tg.MaTacGia
            WHERE stg.MaSach = s.MaSach
        ) AS DanhSachTacGia,

        (
            SELECT COUNT(*)
            FROM CUONSACH cs
            WHERE cs.MaSach = s.MaSach
        ) AS TongSoCuonSach,

        (
            SELECT COUNT(*)
            FROM VW_SachCoSan v
            WHERE v.MaSach = s.MaSach
        ) AS SoCuonCoSan

    FROM SACH s

    INNER JOIN THELOAI tl
        ON s.MaTheLoai = tl.MaTheLoai

    WHERE
        v_TuKhoa = ''

        OR LOCATE(v_TuKhoa, s.MaSach) > 0

        OR LOCATE(v_TuKhoa, s.TenSach) > 0

        OR LOCATE(v_TuKhoa, s.ISBN) > 0

        OR LOCATE(v_TuKhoa, s.NhaXuatBan) > 0

        OR LOCATE(v_TuKhoa, tl.TenTheLoai) > 0

        OR EXISTS (
            SELECT 1
            FROM SACH_TACGIA stg
            INNER JOIN TACGIA tg
                ON stg.MaTacGia = tg.MaTacGia
            WHERE stg.MaSach = s.MaSach
                AND LOCATE(
                    v_TuKhoa,
                    tg.TenTacGia
                ) > 0
        )

    ORDER BY s.TenSach, s.MaSach;

END$$

DELIMITER ;


CALL SP_TimKiemSach('Đắc Nhân Tâm');

CALL SP_TimKiemSach('MySQL');

CALL SP_TimKiemSach('Nguyễn Nhật Ánh');

CALL SP_TimKiemSach('Công nghệ thông tin');

CALL SP_TimKiemSach('');

CALL SP_TimKiemSach(NULL);

#Xây dựng SP_LichSuMuon
-- ==================================================
-- PROCEDURE 02: SP_LichSuMuon
-- Tra cuu lich su muon tra cua doc gia
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_LichSuMuon (
    IN p_MaDocGia VARCHAR(10)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_TonTai INT DEFAULT 0;

    SET v_MaDocGia = UPPER(
        TRIM(COALESCE(p_MaDocGia, ''))
    );

    -- 1. Kiem tra ma doc gia
    IF v_MaDocGia = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'LS01: Ma doc gia khong duoc de trong';

    END IF;

    -- 2. Kiem tra doc gia ton tai
    SELECT COUNT(*)
    INTO v_TonTai
    FROM DOCGIA
    WHERE MaDocGia = v_MaDocGia;

    IF v_TonTai = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'LS02: Doc gia khong ton tai';

    END IF;

    -- 3. Tra cuu lich su muon
    SELECT
        dg.MaDocGia,
        dg.HoTen AS TenDocGia,

        pm.MaPhieu,
        ct.MaChiTiet,

        nv.MaNhanVien,
        nv.HoTen AS TenNhanVien,

        s.MaSach,
        s.TenSach,
        cs.MaCuonSach,

        pm.NgayMuon,
        pm.HanTra,
        ct.NgayTra,
        ct.TinhTrangLucTra,

        CASE

            WHEN ct.NgayTra IS NOT NULL
                AND ct.NgayTra > pm.HanTra
                THEN 'DaTraTre'

            WHEN ct.NgayTra IS NOT NULL
                THEN 'DaTra'

            WHEN CURDATE() > pm.HanTra
                THEN 'QuaHan'

            ELSE 'DangMuon'

        END AS TrangThaiMuon,

        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) AS SoNgayQuaHan

    FROM PHIEUMUON pm

    INNER JOIN DOCGIA dg
        ON pm.MaDocGia = dg.MaDocGia

    INNER JOIN NHANVIEN nv
        ON pm.MaNhanVien = nv.MaNhanVien

    INNER JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu

    INNER JOIN CUONSACH cs
        ON ct.MaCuonSach = cs.MaCuonSach

    INNER JOIN SACH s
        ON cs.MaSach = s.MaSach

    WHERE dg.MaDocGia = v_MaDocGia

    ORDER BY
        pm.NgayMuon DESC,
        pm.MaPhieu DESC,
        ct.MaChiTiet ASC;

END$$

DELIMITER ;

CALL SP_LichSuMuon('DG001');

CALL SP_LichSuMuon('DG002');

CALL SP_LichSuMuon('DG003');

CALL SP_LichSuMuon('DG004');

CALL SP_LichSuMuon('DG005');


#Xây dựng SP_TaoPhieuMuon
-- ==================================================
-- PROCEDURE 03: SP_TaoPhieuMuon
-- Tao phieu muon gom nhieu cuon sach
-- Su dung JSON, WHILE, TRANSACTION va EXIT HANDLER
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_TaoPhieuMuon (
    IN p_MaPhieu VARCHAR(10),
    IN p_MaDocGia VARCHAR(10),
    IN p_MaNhanVien VARCHAR(10),
    IN p_NgayMuon DATE,
    IN p_HanTra DATE,
    IN p_DanhSachSach JSON
)
MODIFIES SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_SoLuongSach INT DEFAULT 0;
    DECLARE v_Index INT DEFAULT 0;

    DECLARE v_PhanTu JSON;
    DECLARE v_MaChiTiet VARCHAR(10);
    DECLARE v_MaCuonSach VARCHAR(10);

    DECLARE v_RawMaChiTiet LONGTEXT;
    DECLARE v_RawMaCuonSach LONGTEXT;

    DECLARE v_MaPhieu VARCHAR(10);
    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_MaNhanVien VARCHAR(10);

    -- ==============================================
    -- PHAN 1: KIEM TRA THAM SO DAU VAO
    -- ==============================================

    SET v_MaPhieu = UPPER(
        TRIM(COALESCE(p_MaPhieu, ''))
    );

    SET v_MaDocGia = UPPER(
        TRIM(COALESCE(p_MaDocGia, ''))
    );

    SET v_MaNhanVien = UPPER(
        TRIM(COALESCE(p_MaNhanVien, ''))
    );

    -- 1. Kiem tra cac ma dinh danh
    IF v_MaPhieu = ''
        OR v_MaDocGia = ''
        OR v_MaNhanVien = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM01: Thieu thong tin dinh danh phieu muon';

    END IF;

    -- 2. Kiem tra ngay muon va han tra
    IF p_NgayMuon IS NULL
        OR p_HanTra IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM02: Ngay muon va han tra la bat buoc';

    END IF;

    IF p_NgayMuon > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM03: Ngay muon khong duoc o tuong lai';

    END IF;

    IF p_HanTra < p_NgayMuon THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM04: Han tra khong duoc truoc ngay muon';

    END IF;

    -- 3. Kiem tra danh sach JSON
    IF p_DanhSachSach IS NULL
        OR JSON_TYPE(p_DanhSachSach) <> 'ARRAY' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM05: Danh sach sach phai la mang JSON';

    END IF;

    SET v_SoLuongSach = JSON_LENGTH(
        p_DanhSachSach
    );

    IF v_SoLuongSach = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'PM06: Phieu muon phai co it nhat mot cuon sach';

    END IF;

    -- ==============================================
    -- PHAN 2: KIEM TRA CAU TRUC TUNG PHAN TU JSON
    -- ==============================================

    SET v_Index = 0;

    WHILE v_Index < v_SoLuongSach DO

        SET v_PhanTu = JSON_EXTRACT(
            p_DanhSachSach,
            CONCAT('$[', v_Index, ']')
        );

        IF JSON_TYPE(v_PhanTu) <> 'OBJECT' THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM07: Phan tu danh sach phai la JSON Object';

        END IF;

        -- Kiem tra su ton tai va kieu du lieu
        IF COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaChiTiet'
                )
            ),
            ''
        ) <> 'STRING'

        OR COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaCuonSach'
                )
            ),
            ''
        ) <> 'STRING' THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM08: MaChiTiet va MaCuonSach phai la chuoi';

        END IF;

        -- Lay gia tri truoc khi gan vao VARCHAR(10)
        SET v_RawMaChiTiet = TRIM(
            JSON_UNQUOTE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaChiTiet'
                )
            )
        );

        SET v_RawMaCuonSach = TRIM(
            JSON_UNQUOTE(
                JSON_EXTRACT(
                    v_PhanTu,
                    '$.MaCuonSach'
                )
            )
        );

        -- Kiem tra do dai de tranh cat mat du lieu
        IF CHAR_LENGTH(v_RawMaChiTiet) = 0
            OR CHAR_LENGTH(v_RawMaChiTiet) > 10
            OR CHAR_LENGTH(v_RawMaCuonSach) = 0
            OR CHAR_LENGTH(v_RawMaCuonSach) > 10 THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM09: Ma chi tiet hoac ma cuon sach khong hop le';

        END IF;

        SET v_Index = v_Index + 1;

    END WHILE;

    -- ==============================================
    -- PHAN 3: THUC HIEN GIAO DICH LAP PHIEU MUON
    -- ==============================================

    BEGIN

        DECLARE v_DaBatDau BOOLEAN DEFAULT FALSE;

        DECLARE EXIT HANDLER FOR SQLEXCEPTION
        BEGIN

            IF v_DaBatDau THEN
                ROLLBACK;
            END IF;

            RESIGNAL;

        END;

        START TRANSACTION;

        SET v_DaBatDau = TRUE;

        -- 4. Kiem tra doc gia
        IF NOT EXISTS (
            SELECT 1
            FROM DOCGIA
            WHERE MaDocGia = v_MaDocGia
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM10: Doc gia khong ton tai';

        END IF;

        -- 5. Kiem tra nhan vien
        IF NOT EXISTS (
            SELECT 1
            FROM NHANVIEN
            WHERE MaNhanVien = v_MaNhanVien
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM11: Nhan vien khong ton tai';

        END IF;

        -- 6. Kiem tra trung ma phieu
        IF EXISTS (
            SELECT 1
            FROM PHIEUMUON
            WHERE MaPhieu = v_MaPhieu
        ) THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'PM12: Ma phieu muon da ton tai';

        END IF;

        -- 7. Them phieu muon
        INSERT INTO PHIEUMUON (
            MaPhieu,
            MaDocGia,
            MaNhanVien,
            NgayMuon,
            HanTra
        )
        VALUES (
            v_MaPhieu,
            v_MaDocGia,
            v_MaNhanVien,
            p_NgayMuon,
            p_HanTra
        );

        -- 8. Duyet danh sach sach
        SET v_Index = 0;

        WHILE v_Index < v_SoLuongSach DO

            SET v_PhanTu = JSON_EXTRACT(
                p_DanhSachSach,
                CONCAT('$[', v_Index, ']')
            );

            SET v_MaChiTiet = UPPER(
                TRIM(
                    JSON_UNQUOTE(
                        JSON_EXTRACT(
                            v_PhanTu,
                            '$.MaChiTiet'
                        )
                    )
                )
            );

            SET v_MaCuonSach = UPPER(
                TRIM(
                    JSON_UNQUOTE(
                        JSON_EXTRACT(
                            v_PhanTu,
                            '$.MaCuonSach'
                        )
                    )
                )
            );

            -- 9. Them chi tiet muon
            -- Trigger tu dong kiem tra dieu kien muon
            INSERT INTO CHITIETMUON (
                MaChiTiet,
                MaPhieu,
                MaCuonSach,
                NgayTra,
                TinhTrangLucTra
            )
            VALUES (
                v_MaChiTiet,
                v_MaPhieu,
                v_MaCuonSach,
                NULL,
                NULL
            );

            SET v_Index = v_Index + 1;

        END WHILE;

        -- 10. Xac nhan giao dich
        COMMIT;

        SET v_DaBatDau = FALSE;

    END;

    -- ==============================================
    -- PHAN 4: TRA VE KET QUA
    -- ==============================================

    SELECT
        v_MaPhieu AS MaPhieu,
        v_SoLuongSach AS SoCuonSach,
        'ThanhCong' AS KetQua;

END$$

DELIMITER ;



#Xây dựng SP_TraSach
-- ==================================================
-- PROCEDURE 04: SP_TraSach
-- Xu ly tra tung cuon sach
-- ==================================================

DELIMITER $$

CREATE PROCEDURE SP_TraSach (
    IN p_MaChiTiet VARCHAR(10),
    IN p_NgayTra DATE,
    IN p_TinhTrang VARCHAR(20)
)
MODIFIES SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_MaChiTiet VARCHAR(10);
    DECLARE v_TinhTrang VARCHAR(20);
    DECLARE v_SoDongCapNhat INT DEFAULT 0;

    SET v_MaChiTiet = UPPER(
        TRIM(COALESCE(p_MaChiTiet, ''))
    );

    SET v_TinhTrang = TRIM(
        COALESCE(p_TinhTrang, '')
    );

    -- 1. Kiem tra ma chi tiet
    IF v_MaChiTiet = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS01: Ma chi tiet muon khong duoc de trong';

    END IF;

    -- 2. Kiem tra ngay tra
    IF p_NgayTra IS NULL THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS02: Ngay tra khong duoc de trong';

    END IF;

    IF p_NgayTra > CURDATE() THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS03: Ngay tra khong duoc o tuong lai';

    END IF;

    -- 3. Kiem tra tinh trang luc tra
    IF BINARY v_TinhTrang
        NOT IN ('Tot', 'HuHong') THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS04: Tinh trang luc tra khong hop le';

    END IF;

    -- 4. Cap nhat chi tiet dang muon
    -- Trigger kiem tra ngay tra va cap nhat CUONSACH
    UPDATE CHITIETMUON
    SET
        NgayTra = p_NgayTra,
        TinhTrangLucTra = v_TinhTrang
    WHERE MaChiTiet = v_MaChiTiet
        AND NgayTra IS NULL;

    SET v_SoDongCapNhat = ROW_COUNT();

    -- 5. Kiem tra ket qua cap nhat
    IF v_SoDongCapNhat = 0 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TS05: Luot muon khong ton tai hoac da tra';

    END IF;

    -- 6. Tra ve thong tin ket qua
    SELECT
        ct.MaChiTiet,
        ct.MaPhieu,
        ct.MaCuonSach,
        pm.NgayMuon,
        pm.HanTra,
        ct.NgayTra,
        ct.TinhTrangLucTra,
        cs.TinhTrangVatLy,

        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) AS SoNgayQuaHan,

        'ThanhCong' AS KetQua

    FROM CHITIETMUON ct

    INNER JOIN PHIEUMUON pm
        ON ct.MaPhieu = pm.MaPhieu

    INNER JOIN CUONSACH cs
        ON ct.MaCuonSach = cs.MaCuonSach

    WHERE ct.MaChiTiet = v_MaChiTiet;

END$$

DELIMITER ;








#Kiểm tra
SHOW PROCEDURE STATUS
WHERE Db = DATABASE();

SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
    AND ROUTINE_TYPE = 'PROCEDURE'
ORDER BY ROUTINE_NAME;

SELECT
    SPECIFIC_NAME AS ProcedureName,
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DTD_IDENTIFIER
FROM INFORMATION_SCHEMA.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
    AND SPECIFIC_NAME IN (
        'SP_TimKiemSach',
        'SP_LichSuMuon',
        'SP_TaoPhieuMuon',
        'SP_TraSach'
    )
ORDER BY
    SPECIFIC_NAME,
    ORDINAL_POSITION;

SHOW CREATE PROCEDURE SP_TimKiemSach;

SHOW CREATE PROCEDURE SP_LichSuMuon;

SHOW CREATE PROCEDURE SP_TaoPhieuMuon;

SHOW CREATE PROCEDURE SP_TraSach;











#Kiểm thử SP_TimKiemSach
CALL SP_TimKiemSach('Đắc Nhân Tâm');

CALL SP_TimKiemSach('S005');

CALL SP_TimKiemSach('Nguyễn Nhật Ánh');

CALL SP_TimKiemSach('Công nghệ thông tin');

CALL SP_TimKiemSach('ZZZ_KHONG_TON_TAI');

CALL SP_TimKiemSach('');

CALL SP_TimKiemSach(NULL);

CALL SP_TimKiemSach('   MySQL   ');



CALL SP_TimKiemSach('%');

CALL SP_TimKiemSach('_');

CALL SP_TimKiemSach(
    ''' OR 1=1 --'
);



#Kiểm thử SP_LichSuMuon
CALL SP_LichSuMuon('DG001');

CALL SP_LichSuMuon('DG003');

CALL SP_LichSuMuon('DG005');

CALL SP_LichSuMuon('DG99999999');

CALL SP_LichSuMuon('');

CALL SP_LichSuMuon(NULL);


#Kiểm thử SP_TaoPhieuMuon
#Chuẩn bị dữ liệu đầu vào dùng chung
SET @NgayMuon = CURDATE();

SET @HanTra = DATE_ADD(
    CURDATE(),
    INTERVAL 14 DAY
);

SET @DanhSachHopLe = JSON_ARRAY(
    JSON_OBJECT(
        'MaChiTiet', 'CTT001',
        'MaCuonSach', 'CS002'
    )
);


#Kiểm thử tham số đầu vào
CALL SP_TaoPhieuMuon(
    '',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    NULL,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_SUB(CURDATE(), INTERVAL 1 DAY),
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_OBJECT(
        'MaChiTiet', 'CTT001',
        'MaCuonSach', 'CS002'
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    NULL
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY()
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY('CS002')
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 123,
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT1234567890123',
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG99999999',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV99999999',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

CALL SP_TaoPhieuMuon(
    'PM001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);

SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';


SELECT *
FROM PHIEUMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';


#Kiểm thử phối hợp với Trigger và tự động ROLLBACK
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS001'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS003'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS99999999'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT001',
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS002'
        )
    )
);


SELECT COUNT(*) AS SoPhieuMuon
FROM PHIEUMUON;

SELECT COUNT(*) AS SoChiTietMuon
FROM CHITIETMUON;

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS004'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT003',
            'MaCuonSach', 'CS003'
        )
    )
);



SELECT
    (
        SELECT COUNT(*)
        FROM PHIEUMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoPhieuKiemThu,

    (
        SELECT COUNT(*)
        FROM CHITIETMUON
        WHERE MaPhieu = 'PMT001'
    ) AS SoChiTietKiemThu;



#Kiểm thử COMMIT thành công
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    @DanhSachHopLe
);







#TC_SP_34 – Lập phiếu mượn nhiều cuốn sách
CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    @NgayMuon,
    @HanTra,
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT002',
            'MaCuonSach', 'CS004'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTT003',
            'MaCuonSach', 'CS006'
        )
    )
);



#Kiểm tra
SELECT
    pm.MaPhieu,
    pm.MaDocGia,
    pm.MaNhanVien,
    pm.NgayMuon,
    pm.HanTra,
    COUNT(ct.MaChiTiet) AS SoCuonSach
FROM PHIEUMUON pm
INNER JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.MaPhieu = 'PMT001'
GROUP BY
    pm.MaPhieu,
    pm.MaDocGia,
    pm.MaNhanVien,
    pm.NgayMuon,
    pm.HanTra;

SELECT *
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach IN (
    'CS002',
    'CS004',
    'CS006'
);

CALL SP_LichSuMuon('DG001');



#Kiểm thử SP_TraSach
#Kiểm thử tham số không hợp lệ
CALL SP_TraSach(
    '',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    NULL,
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    'Tot'
);

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'Mat'
);

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    NULL
);

START TRANSACTION;

CALL SP_TraSach(
    'CT99999999',
    CURDATE(),
    'Tot'
);

ROLLBACK;

START TRANSACTION;

CALL SP_TraSach(
    'CT001',
    CURDATE(),
    'Tot'
);

ROLLBACK;

START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    '2026-11-19',
    'Tot'
);

ROLLBACK;


#Kiểm thử trả sách hợp lệ
#TC_SP_42 – Trả sách tình trạng tốt
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'Tot'
);

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS010';

SELECT *
FROM VW_SachQuaHan
WHERE MaCuonSach = 'CS010';

ROLLBACK;

#TC_SP_43 – Trả sách tình trạng hư hỏng
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    CURDATE(),
    'HuHong'
);

SELECT
    ct.MaChiTiet,
    ct.NgayTra,
    ct.TinhTrangLucTra,
    cs.TinhTrangVatLy
FROM CHITIETMUON ct
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
WHERE ct.MaChiTiet = 'CT005';

ROLLBACK;

#TC_SP_44 – Trả sách quá hạn
START TRANSACTION;

CALL SP_TraSach(
    'CT005',
    '2026-12-07',
    'Tot'
);

CALL SP_LichSuMuon('DG003');

ROLLBACK;

#7A.7.35. Kiểm thử trả từng cuốn trong phiếu mượn
#TC_SP_45 – Trả một phần phiếu mượn
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

SELECT
    MaChiTiet,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001'
ORDER BY MaChiTiet;

ROLLBACK;

#TC_SP_46 – Trả toàn bộ phiếu trong một Transaction
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CTT002',
    CURDATE(),
    'Tot'
);

CALL SP_TraSach(
    'CTT003',
    CURDATE(),
    'HuHong'
);

kiểm tra:
SELECT
    COUNT(*) AS TongSoCuon,
    SUM(NgayTra IS NOT NULL) AS SoCuonDaTra,
    SUM(NgayTra IS NULL) AS SoCuonChuaTra
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

SELECT
    MaCuonSach,
    TinhTrangVatLy
FROM CUONSACH
WHERE MaCuonSach IN (
    'CS002',
    'CS004',
    'CS006'
);

ROLLBACK;

#TC_SP_47 – Một thao tác trả sách thất bại trong giao dịch nhiều sách
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);
#Thao tác đầu tiên thành công

CALL SP_TraSach(
    'CTT002',
    CURDATE(),
    'Mat'
);
#Thao tác thứ 2 phát sinh lỗi


ROLLBACK;

SELECT *
FROM CHITIETMUON
WHERE MaPhieu = 'PMT001';

#7A.7.36. TC_SP_48 – Kiểm thử COMMIT trả sách
START TRANSACTION;

CALL SP_TraSach(
    'CTT001',
    CURDATE(),
    'Tot'
);

COMMIT;

USE QuanLyThuVienMini_Test;

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet = 'CTT001';

SELECT *
FROM VW_SachCoSan
WHERE MaCuonSach = 'CS002';




#Kiểm thử xử lý giao dịch đồng thời
#Hai nhân viên đồng thời lập phiếu mượn
SELECT CONNECTION_ID();

USE QuanLyThuVienMini_Test;

CALL SP_TaoPhieuMuon(
    'PMT001',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTT001',
            'MaCuonSach', 'CS002'
        )
    )
);




SELECT
    MaPhieu,
    MaDocGia,
    MaNhanVien
FROM PHIEUMUON
WHERE MaPhieu IN (
    'PMT001',
    'PMT002'
);

SELECT
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra
FROM CHITIETMUON
WHERE MaCuonSach = 'CS002'
    AND NgayTra IS NULL;

SELECT pm.MaPhieu
FROM PHIEUMUON pm
LEFT JOIN CHITIETMUON ct
    ON pm.MaPhieu = ct.MaPhieu
WHERE pm.MaPhieu IN (
    'PMT001',
    'PMT002'
)
GROUP BY pm.MaPhieu
HAVING COUNT(ct.MaChiTiet) = 0;




#SP bổ sung
USE QuanLyThuVienMini_Test;

-- ==================================================
-- 7A.9A.3 - STORED PROCEDURE TRA CUU PHIEU MUON
-- Procedure 01: SP_DanhSachPhieuMuon
-- ==================================================

DROP PROCEDURE IF EXISTS SP_DanhSachPhieuMuon;

DELIMITER $$

CREATE PROCEDURE SP_DanhSachPhieuMuon(
    IN p_TuKhoa VARCHAR(255),
    IN p_TrangThai VARCHAR(20),
    IN p_TuNgay DATE,
    IN p_DenNgay DATE,
    IN p_Trang INT,
    IN p_KichThuocTrang INT
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_TuKhoa VARCHAR(255);
    DECLARE v_TrangThai VARCHAR(20);
    DECLARE v_Trang INT;
    DECLARE v_KichThuocTrang INT;
    DECLARE v_Offset BIGINT DEFAULT 0;
    DECLARE v_TongSoBanGhi BIGINT DEFAULT 0;
    DECLARE v_TongSoTrang BIGINT DEFAULT 0;

    -- ==============================================
    -- 1. Chuan hoa tham so
    -- ==============================================

    SET v_TuKhoa =
        TRIM(COALESCE(p_TuKhoa, ''));

    SET v_TrangThai =
        UPPER(TRIM(COALESCE(p_TrangThai, '')));

    SET v_Trang = COALESCE(p_Trang, 1);

    SET v_KichThuocTrang =
        COALESCE(p_KichThuocTrang, 10);

    -- ==============================================
    -- 2. Kiem tra tham so
    -- ==============================================

    IF v_TrangThai NOT IN (
        '',
        'ALL',
        'DANGMUON',
        'TRAMOTPHAN',
        'DATRA',
        'QUAHAN',
        'CHUACOCHITIET'
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'DSPM01: Trang thai phieu khong hop le';
    END IF;

    IF p_TuNgay IS NOT NULL
       AND p_DenNgay IS NOT NULL
       AND p_TuNgay > p_DenNgay THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'DSPM02: Khoang ngay khong hop le';
    END IF;

    IF v_Trang < 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'DSPM03: So trang phai lon hon 0';
    END IF;

    IF v_KichThuocTrang < 1
       OR v_KichThuocTrang > 100 THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'DSPM04: Kich thuoc trang tu 1 den 100';
    END IF;

    -- ==============================================
    -- 3. Dem tong so phieu thoa man dieu kien
    -- ==============================================

    SELECT COUNT(*)
    INTO v_TongSoBanGhi
    FROM PHIEUMUON pm
    INNER JOIN DOCGIA dg
        ON pm.MaDocGia = dg.MaDocGia
    INNER JOIN NHANVIEN nv
        ON pm.MaNhanVien = nv.MaNhanVien
    WHERE
        (
            v_TuKhoa = ''
            OR LOCATE(v_TuKhoa, pm.MaPhieu) > 0
            OR LOCATE(v_TuKhoa, dg.MaDocGia) > 0
            OR LOCATE(v_TuKhoa, dg.HoTen) > 0
            OR LOCATE(v_TuKhoa, nv.MaNhanVien) > 0
            OR LOCATE(v_TuKhoa, nv.HoTen) > 0
            OR EXISTS (
                SELECT 1
                FROM CHITIETMUON ct
                INNER JOIN CUONSACH cs
                    ON ct.MaCuonSach = cs.MaCuonSach
                INNER JOIN SACH s
                    ON cs.MaSach = s.MaSach
                WHERE ct.MaPhieu = pm.MaPhieu
                  AND (
                      LOCATE(
                          v_TuKhoa, cs.MaCuonSach
                      ) > 0
                      OR LOCATE(
                          v_TuKhoa, s.MaSach
                      ) > 0
                      OR LOCATE(
                          v_TuKhoa, s.TenSach
                      ) > 0
                  )
            )
        )
        AND (
            p_TuNgay IS NULL
            OR pm.NgayMuon >= p_TuNgay
        )
        AND (
            p_DenNgay IS NULL
            OR pm.NgayMuon <= p_DenNgay
        )
        AND (
            v_TrangThai IN ('', 'ALL')
            OR UPPER(
                FN_TrangThaiPhieuMuon(pm.MaPhieu)
            ) = v_TrangThai
        );

    -- ==============================================
    -- 4. Tinh thong tin phan trang
    -- ==============================================

    SET v_TongSoTrang =
        CEIL(v_TongSoBanGhi / v_KichThuocTrang);

    SET v_Offset =
        (CAST(v_Trang AS UNSIGNED) - 1)
        * v_KichThuocTrang;

    -- ==============================================
    -- 5. Result Set 1: Thong tin phan trang
    -- ==============================================

    SELECT
        v_TongSoBanGhi AS TongSoBanGhi,
        v_TongSoTrang AS TongSoTrang,
        v_Trang AS TrangHienTai,
        v_KichThuocTrang AS KichThuocTrang;

    -- ==============================================
    -- 6. Result Set 2: Danh sach phieu muon
    -- ==============================================

    WITH PhieuPhuHop AS (
        SELECT
            pm.MaPhieu,
            pm.MaDocGia,
            dg.HoTen AS TenDocGia,
            pm.MaNhanVien,
            nv.HoTen AS TenNhanVien,
            pm.NgayMuon,
            pm.HanTra
        FROM PHIEUMUON pm
        INNER JOIN DOCGIA dg
            ON pm.MaDocGia = dg.MaDocGia
        INNER JOIN NHANVIEN nv
            ON pm.MaNhanVien = nv.MaNhanVien
        WHERE
            (
                v_TuKhoa = ''
                OR LOCATE(v_TuKhoa, pm.MaPhieu) > 0
                OR LOCATE(v_TuKhoa, dg.MaDocGia) > 0
                OR LOCATE(v_TuKhoa, dg.HoTen) > 0
                OR LOCATE(v_TuKhoa, nv.MaNhanVien) > 0
                OR LOCATE(v_TuKhoa, nv.HoTen) > 0
                OR EXISTS (
                    SELECT 1
                    FROM CHITIETMUON ct
                    INNER JOIN CUONSACH cs
                        ON ct.MaCuonSach = cs.MaCuonSach
                    INNER JOIN SACH s
                        ON cs.MaSach = s.MaSach
                    WHERE ct.MaPhieu = pm.MaPhieu
                      AND (
                          LOCATE(
                              v_TuKhoa, cs.MaCuonSach
                          ) > 0
                          OR LOCATE(
                              v_TuKhoa, s.MaSach
                          ) > 0
                          OR LOCATE(
                              v_TuKhoa, s.TenSach
                          ) > 0
                      )
                )
            )
            AND (
                p_TuNgay IS NULL
                OR pm.NgayMuon >= p_TuNgay
            )
            AND (
                p_DenNgay IS NULL
                OR pm.NgayMuon <= p_DenNgay
            )
            AND (
                v_TrangThai IN ('', 'ALL')
                OR UPPER(
                    FN_TrangThaiPhieuMuon(pm.MaPhieu)
                ) = v_TrangThai
            )
        ORDER BY
            pm.NgayMuon DESC,
            pm.MaPhieu DESC
        LIMIT v_KichThuocTrang
        OFFSET v_Offset
    ),
    ThongKePhieu AS (
        SELECT
            p.MaPhieu,
            p.MaDocGia,
            p.TenDocGia,
            p.MaNhanVien,
            p.TenNhanVien,
            p.NgayMuon,
            p.HanTra,

            COUNT(ct.MaChiTiet) AS TongSoCuon,

            COUNT(ct.NgayTra) AS SoCuonDaTra,

            COUNT(ct.MaChiTiet)
                - COUNT(ct.NgayTra)
                AS SoCuonChuaTra,

            SUM(
                CASE
                    WHEN ct.MaChiTiet IS NOT NULL
                     AND ct.NgayTra IS NULL
                     AND p.HanTra < CURDATE()
                    THEN 1
                    ELSE 0
                END
            ) AS SoCuonQuaHan

        FROM PhieuPhuHop p
        LEFT JOIN CHITIETMUON ct
            ON p.MaPhieu = ct.MaPhieu
        GROUP BY
            p.MaPhieu,
            p.MaDocGia,
            p.TenDocGia,
            p.MaNhanVien,
            p.TenNhanVien,
            p.NgayMuon,
            p.HanTra
    )
    SELECT
        tk.*,

        CASE
            WHEN tk.TongSoCuon = 0
                THEN 'ChuaCoChiTiet'

            WHEN tk.TongSoCuon = tk.SoCuonDaTra
                THEN 'DaTra'

            WHEN tk.HanTra < CURDATE()
                THEN 'QuaHan'

            WHEN tk.SoCuonDaTra > 0
                THEN 'TraMotPhan'

            ELSE 'DangMuon'
        END AS TrangThaiPhieu

    FROM ThongKePhieu tk
    ORDER BY
        tk.NgayMuon DESC,
        tk.MaPhieu DESC;

END$$

DELIMITER ;


CALL SP_DanhSachPhieuMuon(
    NULL,
    NULL,
    NULL,
    NULL,
    1,
    10
);




CALL SP_DanhSachPhieuMuon(
    'DG001', NULL, NULL, NULL, 1, 10
);


CALL SP_DanhSachPhieuMuon(
    'MySQL', NULL, NULL, NULL, 1, 10
);



CALL SP_DanhSachPhieuMuon(
    NULL,
    NULL,
    '2026-12-01',
    '2026-12-31',
    1,
    10
);



CALL SP_DanhSachPhieuMuon(
    'DG001',
    'QuaHan',
    '2026-12-01',
    '2026-12-31',
    1,
    10
);









-- ==================================================
-- Procedure 02: SP_ChiTietPhieuMuon
-- ==================================================

DROP PROCEDURE IF EXISTS SP_ChiTietPhieuMuon;

DELIMITER $$

CREATE PROCEDURE SP_ChiTietPhieuMuon(
    IN p_MaPhieu VARCHAR(10)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    DECLARE v_MaPhieu VARCHAR(10);

    -- ==============================================
    -- 1. Chuan hoa tham so
    -- ==============================================

    SET v_MaPhieu =
        UPPER(TRIM(COALESCE(p_MaPhieu, '')));

    -- ==============================================
    -- 2. Kiem tra dau vao
    -- ==============================================

    IF v_MaPhieu = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'CTPM01: Ma phieu khong duoc de trong';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM PHIEUMUON pm
        WHERE pm.MaPhieu = v_MaPhieu
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'CTPM02: Phieu muon khong ton tai';
    END IF;

    -- ==============================================
    -- 3. Result Set 1: Thong tin chung cua phieu
    -- ==============================================

    SELECT
        pm.MaPhieu,

        dg.MaDocGia,
        dg.HoTen AS TenDocGia,
        dg.SoDienThoai AS DienThoaiDocGia,
        dg.Email AS EmailDocGia,

        nv.MaNhanVien,
        nv.HoTen AS TenNhanVien,

        pm.NgayMuon,
        pm.HanTra,

        COUNT(ct.MaChiTiet) AS TongSoCuon,

        COUNT(ct.NgayTra) AS SoCuonDaTra,

        COUNT(ct.MaChiTiet)
            - COUNT(ct.NgayTra)
            AS SoCuonChuaTra,

        SUM(
            CASE
                WHEN ct.MaChiTiet IS NOT NULL
                 AND ct.NgayTra IS NULL
                 AND pm.HanTra < CURDATE()
                THEN 1
                ELSE 0
            END
        ) AS SoCuonQuaHan,

        SUM(
            CASE
                WHEN ct.NgayTra IS NOT NULL
                 AND ct.NgayTra > pm.HanTra
                THEN 1
                ELSE 0
            END
        ) AS SoCuonDaTraTre,

        COALESCE(
            ROUND(
                COUNT(ct.NgayTra) * 100.0
                / NULLIF(COUNT(ct.MaChiTiet), 0),
                2
            ),
            0
        ) AS TyLeDaTra,

        FN_TrangThaiPhieuMuon(pm.MaPhieu)
            AS TrangThaiPhieu

    FROM PHIEUMUON pm
    INNER JOIN DOCGIA dg
        ON pm.MaDocGia = dg.MaDocGia
    INNER JOIN NHANVIEN nv
        ON pm.MaNhanVien = nv.MaNhanVien
    LEFT JOIN CHITIETMUON ct
        ON pm.MaPhieu = ct.MaPhieu

    WHERE pm.MaPhieu = v_MaPhieu

    GROUP BY
        pm.MaPhieu,
        dg.MaDocGia,
        dg.HoTen,
        dg.SoDienThoai,
        dg.Email,
        nv.MaNhanVien,
        nv.HoTen,
        pm.NgayMuon,
        pm.HanTra;

    -- ==============================================
    -- 4. Result Set 2: Chi tiet tung cuon sach
    -- ==============================================

    SELECT
        ct.MaChiTiet,
        ct.MaPhieu,

        cs.MaCuonSach,

        s.MaSach,
        s.TenSach,
        s.ISBN,

        pm.NgayMuon,
        pm.HanTra,

        ct.NgayTra,
        ct.TinhTrangLucTra,

        cs.TinhTrangVatLy
            AS TinhTrangVatLyHienTai,

        CASE
            WHEN ct.NgayTra IS NOT NULL
             AND ct.NgayTra > pm.HanTra
                THEN 'DaTraTre'

            WHEN ct.NgayTra IS NOT NULL
                THEN 'DaTra'

            WHEN pm.HanTra < CURDATE()
                THEN 'QuaHan'

            ELSE 'DangMuon'
        END AS TrangThaiChiTiet,

        FN_SoNgayQuaHan(
            pm.HanTra,
            ct.NgayTra
        ) AS SoNgayQuaHan,

        DATEDIFF(
            COALESCE(ct.NgayTra, CURDATE()),
            pm.NgayMuon
        ) AS SoNgayMuon,

        CASE
            WHEN ct.NgayTra IS NULL
                THEN GREATEST(
                    DATEDIFF(
                        pm.HanTra,
                        CURDATE()
                    ),
                    0
                )
            ELSE NULL
        END AS SoNgayConLai,

        CASE
            WHEN ct.NgayTra IS NULL THEN 1
            ELSE 0
        END AS CoTheTra

    FROM CHITIETMUON ct
    INNER JOIN PHIEUMUON pm
        ON ct.MaPhieu = pm.MaPhieu
    INNER JOIN CUONSACH cs
        ON ct.MaCuonSach = cs.MaCuonSach
    INNER JOIN SACH s
        ON cs.MaSach = s.MaSach

    WHERE ct.MaPhieu = v_MaPhieu

    ORDER BY
        CASE
            WHEN ct.NgayTra IS NULL THEN 0
            ELSE 1
        END,
        ct.MaChiTiet ASC;

END$$

DELIMITER ;


CALL SP_ChiTietPhieuMuon('PM001');

CALL SP_ChiTietPhieuMuon('PM003');

CALL SP_ChiTietPhieuMuon('PM004');



SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_TYPE = 'PROCEDURE'
ORDER BY ROUTINE_NAME;


#Nhóm A – Kiểm thử tìm kiếm phiếu mượn
-- TC_SPX_01: Khong tim kiem
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 10
);

-- TC_SPX_02: Tu khoa rong
CALL SP_DanhSachPhieuMuon(
    '', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_03: Tim theo ma phieu
CALL SP_DanhSachPhieuMuon(
    'PM003', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_04: Tim theo ma doc gia
CALL SP_DanhSachPhieuMuon(
    'DG001', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_05: Tim theo ten doc gia
CALL SP_DanhSachPhieuMuon(
    'Nguyễn Văn An', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_06: Tim theo ma nhan vien
CALL SP_DanhSachPhieuMuon(
    'NV001', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_07: Tim theo ma cuon sach
CALL SP_DanhSachPhieuMuon(
    'CS001', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_08: Tim theo ten sach
CALL SP_DanhSachPhieuMuon(
    'MySQL', NULL, NULL, NULL, 1, 10
);

-- TC_SPX_09: Tu khoa khong ton tai
CALL SP_DanhSachPhieuMuon(
    'ZZ_NO_RESULT_123',
    NULL, NULL, NULL, 1, 10
);

-- TC_SPX_10: Khoang trang va ky tu dac biet
CALL SP_DanhSachPhieuMuon(
    '  PM003  ', NULL, NULL, NULL, 1, 10
);

CALL SP_DanhSachPhieuMuon(
    '%', NULL, NULL, NULL, 1, 10
);

CALL SP_DanhSachPhieuMuon(
    '_', NULL, NULL, NULL, 1, 10
);


#Nhóm B – Kiểm thử lọc trạng thái và thời gian
-- TC_SPX_11: Loc phieu da tra
CALL SP_DanhSachPhieuMuon(
    NULL, 'DaTra', NULL, NULL, 1, 10
);

-- TC_SPX_12: Loc phieu qua han
CALL SP_DanhSachPhieuMuon(
    NULL, 'QuaHan', NULL, NULL, 1, 10
);

-- TC_SPX_13: Loc phieu dang muon
CALL SP_DanhSachPhieuMuon(
    NULL, 'DangMuon', NULL, NULL, 1, 10
);

-- TC_SPX_14: Loc phieu tra mot phan
CALL SP_DanhSachPhieuMuon(
    NULL, 'TraMotPhan', NULL, NULL, 1, 10
);

-- TC_SPX_15: Chuan hoa trang thai
CALL SP_DanhSachPhieuMuon(
    NULL, '  datra  ', NULL, NULL, 1, 10
);

-- TC_SPX_16: Loc tu ngay
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, '2026-12-01', NULL, 1, 10
);

-- TC_SPX_17: Loc den ngay
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, '2026-11-30', 1, 10
);

-- TC_SPX_18: Loc khoang ngay
CALL SP_DanhSachPhieuMuon(
    NULL, NULL,
    '2026-11-05', '2026-12-01',
    1, 10
);

-- TC_SPX_19: Loc dung mot ngay
CALL SP_DanhSachPhieuMuon(
    NULL, NULL,
    '2026-12-01', '2026-12-01',
    1, 10
);

-- TC_SPX_20: Ket hop nhieu bo loc
CALL SP_DanhSachPhieuMuon(
    'DG001', 'QuaHan',
    '2026-12-01', '2026-12-31',
    1, 10
);


#Nhóm C – Kiểm thử phân trang và tham số không hợp lệ
-- TC_SPX_21: Trang dau tien
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 2
);

-- TC_SPX_22: Trang thu hai
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 2, 2
);

-- TC_SPX_23: Trang cuoi
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 3, 2
);

-- TC_SPX_24: Trang vuot gioi han
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 4, 2
);

-- TC_SPX_25: Tham so phan trang mac dinh
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, NULL, NULL
);

-- TC_SPX_26: Kich thuoc trang bien
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 1
);

CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 100
);


#----
-- TC_SPX_27: Trang thai khong hop le
CALL SP_DanhSachPhieuMuon(
    NULL, 'KhongHopLe', NULL, NULL, 1, 10
);

-- TC_SPX_28: Khoang ngay khong hop le
CALL SP_DanhSachPhieuMuon(
    NULL, NULL,
    '2026-12-31', '2026-12-01',
    1, 10
);

-- TC_SPX_29: So trang khong hop le
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 0, 10
);

CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, -1, 10
);

-- TC_SPX_30: Kich thuoc trang khong hop le
CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 0
);

CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, -1
);

CALL SP_DanhSachPhieuMuon(
    NULL, NULL, NULL, NULL, 1, 101
);




#Nhóm D – Kiểm thử SP_ChiTietPhieuMuon
-- TC_SPX_31: Phieu da tra het
CALL SP_ChiTietPhieuMuon('PM001');

-- TC_SPX_32: Phieu da tra het thu hai
CALL SP_ChiTietPhieuMuon('PM002');

-- TC_SPX_33: Phieu qua han
CALL SP_ChiTietPhieuMuon('PM003');

-- TC_SPX_34: Phieu da tra mot phan, qua han
CALL SP_ChiTietPhieuMuon('PM004');

-- TC_SPX_35: Phieu chua tra cuon nao
CALL SP_ChiTietPhieuMuon('PM005');

-- TC_SPX_36: Chuan hoa ma phieu
CALL SP_ChiTietPhieuMuon(' pm004 ');




-- TC_SPX_37: Ma phieu NULL
CALL SP_ChiTietPhieuMuon(NULL);

-- TC_SPX_38: Ma phieu rong
CALL SP_ChiTietPhieuMuon('');

CALL SP_ChiTietPhieuMuon('   ');

-- TC_SPX_39: Ma phieu khong ton tai
CALL SP_ChiTietPhieuMuon('ZZ_NO_PM');






SELECT
    ct.MaChiTiet,
    ct.MaPhieu,
    ct.MaCuonSach,
    s.TenSach,
    pm.NgayMuon,
    pm.HanTra,
    ct.NgayTra,
    ct.TinhTrangLucTra
FROM CHITIETMUON ct
INNER JOIN PHIEUMUON pm
    ON ct.MaPhieu = pm.MaPhieu
INNER JOIN CUONSACH cs
    ON ct.MaCuonSach = cs.MaCuonSach
INNER JOIN SACH s
    ON cs.MaSach = s.MaSach
WHERE ct.MaPhieu = 'PM004'
ORDER BY ct.MaChiTiet;

CALL SP_ChiTietPhieuMuon('PM004');











#TC_SPX_41 – Tạo phiếu mượn mới và kiểm tra tra cứu
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMX001',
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
    ('CTX001', 'PMX001', 'CS002', NULL, NULL),
    ('CTX002', 'PMX001', 'CS004', NULL, NULL);


CALL SP_DanhSachPhieuMuon(
    'PMX001',
    'DangMuon',
    NULL,
    NULL,
    1,
    10
);



CALL SP_ChiTietPhieuMuon('PMX001');



#TC_SPX_42 – Kiểm tra sau khi trả một phần
CALL SP_TraSach(
    'CTX001',
    CURDATE(),
    'Tot'
);

CALL SP_DanhSachPhieuMuon(
    'PMX001',
    'TraMotPhan',
    NULL,
    NULL,
    1,
    10
);

CALL SP_ChiTietPhieuMuon('PMX001');


#TC_SPX_43 – Kiểm tra sau khi trả toàn bộ
CALL SP_TraSach(
    'CTX002',
    CURDATE(),
    'HuHong'
);

CALL SP_DanhSachPhieuMuon(
    'PMX001',
    'DaTra',
    NULL,
    NULL,
    1,
    10
);

CALL SP_ChiTietPhieuMuon('PMX001');


SELECT
    MaCuonSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach)
        AS TrangThai
FROM CUONSACH
WHERE MaCuonSach IN ('CS002', 'CS004');

ROLLBACK;

CALL SP_DanhSachPhieuMuon(
    'PMX001', NULL, NULL, NULL, 1, 10
);

SELECT *
FROM CHITIETMUON
WHERE MaChiTiet IN ('CTX001', 'CTX002');

SELECT
    MaCuonSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach)
        AS TrangThai
FROM CUONSACH
WHERE MaCuonSach IN ('CS002', 'CS004');

CALL SP_ChiTietPhieuMuon('PMX001');






#TC_SPX_45 – Kiểm thử phiếu quá hạn và trả trễ
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMX002',
    'DG001',
    'NV001',
    DATE_SUB(CURDATE(), INTERVAL 7 DAY),
    DATE_SUB(CURDATE(), INTERVAL 2 DAY)
);

INSERT INTO CHITIETMUON (
    MaChiTiet,
    MaPhieu,
    MaCuonSach,
    NgayTra,
    TinhTrangLucTra
)
VALUES (
    'CTX003',
    'PMX002',
    'CS006',
    NULL,
    NULL
);



CALL SP_DanhSachPhieuMuon(
    'PMX002', 'QuaHan', NULL, NULL, 1, 10
);

CALL SP_ChiTietPhieuMuon('PMX002');



CALL SP_TraSach(
    'CTX003',
    CURDATE(),
    'Tot'
);

CALL SP_ChiTietPhieuMuon('PMX002');

ROLLBACK;


#TC_SPX_46 – Kiểm thử đúng ngày đến hạn
START TRANSACTION;

INSERT INTO PHIEUMUON (
    MaPhieu,
    MaDocGia,
    MaNhanVien,
    NgayMuon,
    HanTra
)
VALUES (
    'PMX002',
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
    'CTX003',
    'PMX002',
    'CS006',
    NULL,
    NULL
);

CALL SP_DanhSachPhieuMuon(
    'PMX002', 'DangMuon', NULL, NULL, 1, 10
);

CALL SP_DanhSachPhieuMuon(
    'PMX002', 'QuaHan', NULL, NULL, 1, 10
);

CALL SP_ChiTietPhieuMuon('PMX002');

ROLLBACK;








#Xây dựng SP_TraNhieuSach
USE QuanLyThuVienMini_Test;

-- ==================================================
-- 7A.9A.4 - STORED PROCEDURE TRA NHIEU SACH
-- SP_TraNhieuSach
-- ==================================================

DROP PROCEDURE IF EXISTS SP_TraNhieuSach;

DELIMITER $$

CREATE PROCEDURE SP_TraNhieuSach(
    IN p_MaPhieu VARCHAR(10),
    IN p_NgayTra DATE,
    IN p_DanhSach JSON
)
MODIFIES SQL DATA
SQL SECURITY INVOKER
BEGIN
    -- ==============================================
    -- 1. Khai bao bien
    -- ==============================================

    DECLARE v_MaPhieu VARCHAR(10);
    DECLARE v_SoLuong INT DEFAULT 0;
    DECLARE v_Index INT DEFAULT 0;

    DECLARE v_PhanTu JSON;
    DECLARE v_MaChiTietRaw LONGTEXT;
    DECLARE v_TinhTrangRaw LONGTEXT;

    DECLARE v_DanhSachChuan JSON;
    DECLARE v_SoMaKhacNhau INT DEFAULT 0;

    DECLARE v_NgayMuon DATE;
    DECLARE v_HanTra DATE;

    DECLARE v_TongSoCuon BIGINT DEFAULT 0;
    DECLARE v_SoCuonDaTra BIGINT DEFAULT 0;
    DECLARE v_SoCuonChuaTra BIGINT DEFAULT 0;
    DECLARE v_SoCuonQuaHan BIGINT DEFAULT 0;

    DECLARE v_TrangThaiPhieu VARCHAR(20);

    DECLARE v_KetQuaChiTiet JSON;

    -- ==============================================
    -- 2. Chuan hoa va kiem tra tham so co ban
    -- ==============================================

    SET v_MaPhieu =
        UPPER(TRIM(COALESCE(p_MaPhieu, '')));

    IF v_MaPhieu = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS01: Ma phieu khong duoc de trong';
    END IF;

    IF p_NgayTra IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS02: Ngay tra khong duoc NULL';
    END IF;

    IF p_NgayTra > CURDATE() THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS03: Ngay tra khong duoc trong tuong lai';
    END IF;

    IF p_DanhSach IS NULL
       OR JSON_TYPE(p_DanhSach) <> 'ARRAY' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS04: Danh sach phai la mang JSON';
    END IF;

    SET v_SoLuong = JSON_LENGTH(p_DanhSach);

    IF v_SoLuong = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS05: Danh sach tra sach khong duoc rong';
    END IF;

    -- ==============================================
    -- 3. Kiem tra va chuan hoa tung phan tu JSON
    -- ==============================================

    SET v_DanhSachChuan = JSON_ARRAY();
    SET v_Index = 0;

    WHILE v_Index < v_SoLuong DO

        SET v_PhanTu = JSON_EXTRACT(
            p_DanhSach,
            CONCAT('$[', v_Index, ']')
        );

        IF JSON_TYPE(v_PhanTu) <> 'OBJECT' THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS06: Phan tu JSON phai la Object';
        END IF;

        IF COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu, '$.MaChiTiet'
                )
            ),
            ''
        ) <> 'STRING'
        OR COALESCE(
            JSON_TYPE(
                JSON_EXTRACT(
                    v_PhanTu, '$.TinhTrangLucTra'
                )
            ),
            ''
        ) <> 'STRING' THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS07: Thieu thuoc tinh hoac sai kieu du lieu';
        END IF;

        SET v_MaChiTietRaw = UPPER(
            TRIM(
                JSON_UNQUOTE(
                    JSON_EXTRACT(
                        v_PhanTu, '$.MaChiTiet'
                    )
                )
            )
        );

        SET v_TinhTrangRaw = TRIM(
            JSON_UNQUOTE(
                JSON_EXTRACT(
                    v_PhanTu, '$.TinhTrangLucTra'
                )
            )
        );

        IF CHAR_LENGTH(v_MaChiTietRaw) < 1
           OR CHAR_LENGTH(v_MaChiTietRaw) > 10 THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS08: Ma chi tiet khong hop le';
        END IF;

        IF BINARY v_TinhTrangRaw
           NOT IN ('Tot', 'HuHong') THEN

            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS09: Tinh trang luc tra khong hop le';
        END IF;

        SET v_DanhSachChuan = JSON_ARRAY_APPEND(
            v_DanhSachChuan,
            '$',
            JSON_OBJECT(
                'MaChiTiet', v_MaChiTietRaw,
                'TinhTrangLucTra', v_TinhTrangRaw
            )
        );

        SET v_Index = v_Index + 1;

    END WHILE;

    -- ==============================================
    -- 4. Kiem tra trung ma chi tiet
    -- ==============================================

    SELECT COUNT(DISTINCT jt.MaChiTiet)
    INTO v_SoMaKhacNhau
    FROM JSON_TABLE(
        v_DanhSachChuan,
        '$[*]'
        COLUMNS (
            MaChiTiet VARCHAR(10)
                PATH '$.MaChiTiet'
        )
    ) AS jt;

    IF v_SoMaKhacNhau <> v_SoLuong THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TNS10: Trung ma chi tiet trong danh sach';
    END IF;

    -- ==============================================
    -- 5. Khoi xu ly Transaction
    -- ==============================================

    BEGIN
        DECLARE v_DaBatDau BOOLEAN DEFAULT FALSE;
        DECLARE v_TimThayPhieu BOOLEAN DEFAULT TRUE;

        -- Xu ly moi loi phat sinh trong giao dich
        DECLARE EXIT HANDLER FOR SQLEXCEPTION
        BEGIN
            IF v_DaBatDau THEN
                ROLLBACK;
            END IF;

            RESIGNAL;
        END;

        START TRANSACTION;

        SET v_DaBatDau = TRUE;

        -- ==========================================
        -- 5.1. Khoa phieu muon
        -- ==========================================

        BEGIN
            DECLARE CONTINUE HANDLER FOR NOT FOUND
                SET v_TimThayPhieu = FALSE;

            SELECT
                pm.NgayMuon,
                pm.HanTra
            INTO
                v_NgayMuon,
                v_HanTra
            FROM PHIEUMUON pm
            WHERE pm.MaPhieu = v_MaPhieu
            FOR UPDATE;
        END;

        IF NOT v_TimThayPhieu THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS11: Phieu muon khong ton tai';
        END IF;

        IF p_NgayTra < v_NgayMuon THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
                'TNS12: Ngay tra truoc ngay muon';
        END IF;

        -- ==========================================
        -- 5.2. Xu ly tung chi tiet theo thu tu co dinh
        -- ==========================================

        BEGIN
            DECLARE v_KetThuc BOOLEAN DEFAULT FALSE;
            DECLARE v_TimThayChiTiet BOOLEAN;

            DECLARE v_MaChiTiet VARCHAR(10);
            DECLARE v_TinhTrang VARCHAR(20);

            DECLARE v_MaPhieuThucTe VARCHAR(10);
            DECLARE v_NgayTraCu DATE;

            DECLARE cur_DanhSach CURSOR FOR
                SELECT
                    jt.MaChiTiet,
                    jt.TinhTrangLucTra
                FROM JSON_TABLE(
                    v_DanhSachChuan,
                    '$[*]'
                    COLUMNS (
                        MaChiTiet VARCHAR(10)
                            PATH '$.MaChiTiet',

                        TinhTrangLucTra VARCHAR(20)
                            PATH '$.TinhTrangLucTra'
                    )
                ) AS jt
                ORDER BY jt.MaChiTiet ASC;

            DECLARE CONTINUE HANDLER FOR NOT FOUND
                SET v_KetThuc = TRUE;

            OPEN cur_DanhSach;

            VongLapTraSach: LOOP

                FETCH cur_DanhSach
                INTO v_MaChiTiet, v_TinhTrang;

                IF v_KetThuc THEN
                    LEAVE VongLapTraSach;
                END IF;

                SET v_TimThayChiTiet = TRUE;
                SET v_MaPhieuThucTe = NULL;
                SET v_NgayTraCu = NULL;

                -- Khoa chi tiet truoc khi kiem tra
                BEGIN
                    DECLARE CONTINUE HANDLER
                    FOR NOT FOUND
                        SET v_TimThayChiTiet = FALSE;

                    SELECT
                        ct.MaPhieu,
                        ct.NgayTra
                    INTO
                        v_MaPhieuThucTe,
                        v_NgayTraCu
                    FROM CHITIETMUON ct
                    WHERE ct.MaChiTiet = v_MaChiTiet
                    FOR UPDATE;
                END;

                IF NOT v_TimThayChiTiet THEN
                    SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT =
                        'TNS13: Chi tiet muon khong ton tai';
                END IF;

                IF v_MaPhieuThucTe <> v_MaPhieu THEN
                    SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT =
                        'TNS14: Chi tiet khong thuoc phieu muon';
                END IF;

                IF v_NgayTraCu IS NOT NULL THEN
                    SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT =
                        'TNS15: Chi tiet da duoc tra';
                END IF;

                -- Cap nhat mot chi tiet muon
                -- Trigger se kiem tra va cap nhat CUONSACH

                UPDATE CHITIETMUON
                SET
                    NgayTra = p_NgayTra,
                    TinhTrangLucTra = v_TinhTrang
                WHERE MaChiTiet = v_MaChiTiet
                  AND MaPhieu = v_MaPhieu
                  AND NgayTra IS NULL;

                IF ROW_COUNT() <> 1 THEN
                    SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT =
                        'TNS16: So dong cap nhat khong hop le';
                END IF;

            END LOOP VongLapTraSach;

            CLOSE cur_DanhSach;

        END;

        -- ==========================================
        -- 5.3. Tong hop thong tin phieu sau khi tra
        -- ==========================================

        SELECT
            COUNT(ct.MaChiTiet),

            COUNT(ct.NgayTra),

            COUNT(ct.MaChiTiet)
                - COUNT(ct.NgayTra),

            COALESCE(
                SUM(
                    CASE
                        WHEN ct.NgayTra IS NULL
                         AND v_HanTra < CURDATE()
                        THEN 1
                        ELSE 0
                    END
                ),
                0
            )
        INTO
            v_TongSoCuon,
            v_SoCuonDaTra,
            v_SoCuonChuaTra,
            v_SoCuonQuaHan
        FROM CHITIETMUON ct
        WHERE ct.MaPhieu = v_MaPhieu;

        SET v_TrangThaiPhieu =
            FN_TrangThaiPhieuMuon(v_MaPhieu);

        -- ==========================================
        -- 5.4. Luu ket qua chi tiet truoc COMMIT
        -- ==========================================

        SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
                'MaChiTiet', ct.MaChiTiet,
                'MaCuonSach', ct.MaCuonSach,
                'MaSach', s.MaSach,
                'TenSach', s.TenSach,
                'NgayTra', ct.NgayTra,
                'TinhTrangLucTra', ct.TinhTrangLucTra,
                'TinhTrangVatLy', cs.TinhTrangVatLy,
                'SoNgayQuaHan',
                    FN_SoNgayQuaHan(
                        v_HanTra,
                        ct.NgayTra
                    )
            )
        )
        INTO v_KetQuaChiTiet
        FROM JSON_TABLE(
            v_DanhSachChuan,
            '$[*]'
            COLUMNS (
                MaChiTiet VARCHAR(10)
                    PATH '$.MaChiTiet'
            )
        ) AS jt
        INNER JOIN CHITIETMUON ct
            ON ct.MaChiTiet = jt.MaChiTiet
        INNER JOIN CUONSACH cs
            ON cs.MaCuonSach = ct.MaCuonSach
        INNER JOIN SACH s
            ON s.MaSach = cs.MaSach;

        -- ==========================================
        -- 5.5. Hoan tat giao dich
        -- ==========================================

        COMMIT;

        SET v_DaBatDau = FALSE;

    END;

    -- ==============================================
    -- 6. Result Set 1: Ket qua giao dich
    -- ==============================================

    SELECT
        v_MaPhieu AS MaPhieu,
        p_NgayTra AS NgayTra,
        v_SoLuong AS SoCuonVuaTra,
        v_TongSoCuon AS TongSoCuon,
        v_SoCuonDaTra AS SoCuonDaTra,
        v_SoCuonChuaTra AS SoCuonChuaTra,
        v_SoCuonQuaHan AS SoCuonQuaHan,
        v_TrangThaiPhieu AS TrangThaiPhieu,
        'ThanhCong' AS KetQua;

    -- ==============================================
    -- 7. Result Set 2: Cac chi tiet vua tra
    -- ==============================================

    SELECT
        jt.MaChiTiet,
        v_MaPhieu AS MaPhieu,
        jt.MaCuonSach,
        jt.MaSach,
        jt.TenSach,
        jt.NgayTra,
        jt.TinhTrangLucTra,
        jt.TinhTrangVatLy,
        jt.SoNgayQuaHan
    FROM JSON_TABLE(
        v_KetQuaChiTiet,
        '$[*]'
        COLUMNS (
            MaChiTiet VARCHAR(10)
                PATH '$.MaChiTiet',

            MaCuonSach VARCHAR(10)
                PATH '$.MaCuonSach',

            MaSach VARCHAR(10)
                PATH '$.MaSach',

            TenSach VARCHAR(255)
                PATH '$.TenSach',

            NgayTra DATE
                PATH '$.NgayTra',

            TinhTrangLucTra VARCHAR(20)
                PATH '$.TinhTrangLucTra',

            TinhTrangVatLy VARCHAR(20)
                PATH '$.TinhTrangVatLy',

            SoNgayQuaHan INT
                PATH '$.SoNgayQuaHan'
        )
    ) AS jt
    ORDER BY jt.MaChiTiet ASC;

END$$

DELIMITER ;





SHOW CREATE PROCEDURE SP_TraNhieuSach;

SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_NAME = 'SP_TraNhieuSach';

SELECT
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DTD_IDENTIFIER
FROM information_schema.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
  AND SPECIFIC_NAME = 'SP_TraNhieuSach'
ORDER BY ORDINAL_POSITION;




#7A.9A.4.8 – Nhóm A: Kiểm tra tham số cơ bản
USE QuanLyThuVienMini_Test;

SET @DanhSachHopLe = JSON_ARRAY(
    JSON_OBJECT(
        'MaChiTiet', 'CT005',
        'TinhTrangLucTra', 'Tot'
    )
);


-- TC_TNS_01: Ma phieu NULL
CALL SP_TraNhieuSach(
    NULL, CURDATE(), @DanhSachHopLe
);

-- TC_TNS_02: Ma phieu rong
CALL SP_TraNhieuSach(
    '', CURDATE(), @DanhSachHopLe
);

-- TC_TNS_03: Ma phieu chi co khoang trang
CALL SP_TraNhieuSach(
    '   ', CURDATE(), @DanhSachHopLe
);

-- TC_TNS_04: Ngay tra NULL
CALL SP_TraNhieuSach(
    'PM003', NULL, @DanhSachHopLe
);

-- TC_TNS_05: Ngay tra trong tuong lai
CALL SP_TraNhieuSach(
    'PM003',
    DATE_ADD(CURDATE(), INTERVAL 1 DAY),
    @DanhSachHopLe
);

-- TC_TNS_06: Danh sach SQL NULL
CALL SP_TraNhieuSach(
    'PM003', CURDATE(), NULL
);

-- TC_TNS_07: JSON khong phai mang
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_OBJECT('MaChiTiet', 'CT005')
);

-- TC_TNS_08: Mang JSON rong
CALL SP_TraNhieuSach(
    'PM003', CURDATE(), JSON_ARRAY()
);

CALL SP_ChiTietPhieuMuon('PM003');




#7A.9A.4.9 – Nhóm B: Kiểm tra cấu trúc JSON
-- TC_TNS_09: Phan tu la chuoi
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY('CT005')
);

-- TC_TNS_10: Phan tu la so
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(123)
);

-- TC_TNS_11: Thieu MaChiTiet
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT('TinhTrangLucTra', 'Tot')
    )
);

-- TC_TNS_12: Thieu TinhTrangLucTra
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT('MaChiTiet', 'CT005')
    )
);

-- TC_TNS_13: MaChiTiet sai kieu du lieu
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 123,
            'TinhTrangLucTra', 'Tot'
        )
    )
);

-- TC_TNS_14: TinhTrangLucTra la JSON null
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', NULL
        )
    )
);

-- TC_TNS_15: MaChiTiet rong
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', '',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

-- TC_TNS_16: MaChiTiet qua 10 ky tu
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT1234567890123',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

-- TC_TNS_17: Tinh trang khong hop le
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', 'Mat'
        )
    )
);

-- TC_TNS_18: Trung ma chi tiet
CALL SP_TraNhieuSach(
    'PM003', CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', 'Tot'
        ),
        JSON_OBJECT(
            'MaChiTiet', ' ct005 ',
            'TinhTrangLucTra', 'HuHong'
        )
    )
);



#7A.9A.4.10 – Nhóm C: Kiểm tra nghiệp vụ
#TC_TNS_19 – Phiếu mượn không tồn tại
CALL SP_TraNhieuSach(
    'ZZ_NO_PM',
    CURDATE(),
    @DanhSachHopLe
);

#TC_TNS_20 – Ngày trả trước ngày mượn
CALL SP_TraNhieuSach(
    'PM003',
    '2026-11-19',
    @DanhSachHopLe
);

#TC_TNS_21 – Chi tiết không tồn tại
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'ZZ_NO_CT',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

#TC_TNS_22 – Chi tiết thuộc phiếu khác
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT007',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

#TC_TNS_23 – Chi tiết đã trả
CALL SP_TraNhieuSach(
    'PM004',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT008',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

#TC_TNS_24 – Trả lại phiếu đã hoàn thành
CALL SP_TraNhieuSach(
    'PM001',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT001',
            'TinhTrangLucTra', 'Tot'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CT002',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

#TC_TNS_25 – Tình trạng sách viết sai quy ước
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', 'tot'
        )
    )
);

#TC_TNS_26 – Tình trạng lúc trả rỗng
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', '   '
        )
    )
);



#7A.9A.4.11 – Nhóm D: Kiểm thử trả sách thành công
#TC_TNS_27 – Trả một cuốn thuộc phiếu nhiều sách
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', 'Tot'
        )
    )
);

CALL SP_ChiTietPhieuMuon('PM003');

SELECT
    MaCuonSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach) AS TrangThai
FROM CUONSACH
WHERE MaCuonSach = 'CS010';


#TC_TNS_28 – Trả cuốn còn lại trong tình trạng hư hỏng
CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT006',
            'TinhTrangLucTra', 'HuHong'
        )
    )
);

SELECT
    MaCuonSach,
    TinhTrangVatLy,
    FN_TrangThaiCuonSach(MaCuonSach) AS TrangThai
FROM CUONSACH
WHERE MaCuonSach = 'CS012';


#TC_TNS_29 – Trả đồng thời hai cuốn sách
CALL SP_TraNhieuSach(
    'PM005',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT009',
            'TinhTrangLucTra', 'Tot'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CT010',
            'TinhTrangLucTra', 'HuHong'
        )
    )
);


#TC_TNS_31 – Trả sách đúng ngày đến hạn
CALL SP_TaoPhieuMuon(
    'PMN001',
    'DG001',
    'NV001',
    CURDATE(),
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTN001',
            'MaCuonSach', 'CS002'
        )
    )
);

CALL SP_TraNhieuSach(
    'PMN001',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTN001',
            'TinhTrangLucTra', 'Tot'
        )
    )
);


#TC_TNS_32 – Trả một phần trong hạn
CALL SP_TaoPhieuMuon(
    'PMN002',
    'DG001',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTN002',
            'MaCuonSach', 'CS002'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTN003',
            'MaCuonSach', 'CS004'
        )
    )
);


CALL SP_TraNhieuSach(
    'PMN002',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTN002',
            'TinhTrangLucTra', 'Tot'
        )
    )
);




#TC_TNS_33 – Trả nhiều cuốn trước hạn, JSON không theo thứ tự
CALL SP_TaoPhieuMuon(
    'PMN003',
    'DG002',
    'NV001',
    CURDATE(),
    DATE_ADD(CURDATE(), INTERVAL 14 DAY),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CTN004',
            'MaCuonSach', 'CS006'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTN005',
            'MaCuonSach', 'CS008'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CTN006',
            'MaCuonSach', 'CS009'
        )
    )
);









#7A.9A.5.6 – Xây dựng SP_DanhSachSachQuaHan
USE QuanLyThuVienMini_Test;

-- ==================================================
-- 7A.9A.5 - STORED PROCEDURE DANH SACH SACH QUA HAN
-- SP_DanhSachSachQuaHan
-- ==================================================

DROP PROCEDURE IF EXISTS SP_DanhSachSachQuaHan;

DELIMITER $$

CREATE PROCEDURE SP_DanhSachSachQuaHan(
    IN p_TuKhoa VARCHAR(255),
    IN p_MaDocGia VARCHAR(10),
    IN p_MaPhieu VARCHAR(10),
    IN p_SoNgayQuaHanMin INT,
    IN p_Page INT,
    IN p_PageSize INT
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN
    -- ==============================================
    -- 1. Khai bao bien
    -- ==============================================

    DECLARE v_TuKhoa VARCHAR(255);
    DECLARE v_MaDocGia VARCHAR(10);
    DECLARE v_MaPhieu VARCHAR(10);

    DECLARE v_SoNgayQuaHanMin INT;
    DECLARE v_Page INT;
    DECLARE v_PageSize INT;
    DECLARE v_Offset BIGINT;

    DECLARE v_TongSoCuon BIGINT DEFAULT 0;
    DECLARE v_TongSoPhieu BIGINT DEFAULT 0;
    DECLARE v_TongSoDocGia BIGINT DEFAULT 0;

    DECLARE v_SoNgayLonNhat INT DEFAULT 0;
    DECLARE v_SoNgayTrungBinh DECIMAL(12,2)
        DEFAULT 0;

    DECLARE v_TotalPages BIGINT DEFAULT 0;

    -- ==============================================
    -- 2. Chuan hoa tham so
    -- ==============================================

    SET v_TuKhoa =
        TRIM(COALESCE(p_TuKhoa, ''));

    SET v_MaDocGia =
        UPPER(TRIM(COALESCE(p_MaDocGia, '')));

    SET v_MaPhieu =
        UPPER(TRIM(COALESCE(p_MaPhieu, '')));

    SET v_SoNgayQuaHanMin =
        COALESCE(p_SoNgayQuaHanMin, 1);

    SET v_Page =
        COALESCE(p_Page, 1);

    SET v_PageSize =
        COALESCE(p_PageSize, 10);

    -- ==============================================
    -- 3. Kiem tra tham so
    -- ==============================================

    IF v_SoNgayQuaHanMin < 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'QH01: So ngay qua han toi thieu phai >= 1';
    END IF;

    IF v_Page < 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'QH02: So trang phai >= 1';
    END IF;

    IF v_PageSize < 1 OR v_PageSize > 100 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'QH03: PageSize phai nam trong khoang 1-100';
    END IF;

    SET v_Offset =
        (CAST(v_Page AS SIGNED) - 1) * v_PageSize;

    -- ==============================================
    -- 4. Thong ke toan bo du lieu sau khi loc
    -- ==============================================

    SELECT
        COUNT(*),

        COUNT(DISTINCT qh.MaPhieu),

        COUNT(DISTINCT qh.MaDocGia),

        COALESCE(
            MAX(qh.SoNgayQuaHan),
            0
        ),

        COALESCE(
            ROUND(AVG(qh.SoNgayQuaHan), 2),
            0
        )

    INTO
        v_TongSoCuon,
        v_TongSoPhieu,
        v_TongSoDocGia,
        v_SoNgayLonNhat,
        v_SoNgayTrungBinh

    FROM VW_SachQuaHan qh

    INNER JOIN DOCGIA dg
        ON dg.MaDocGia = qh.MaDocGia

    INNER JOIN CHITIETMUON ct
        ON ct.MaPhieu = qh.MaPhieu
        AND ct.MaCuonSach = qh.MaCuonSach

    INNER JOIN CUONSACH cs
        ON cs.MaCuonSach = qh.MaCuonSach

    WHERE
        (
            v_TuKhoa = ''

            OR LOCATE(
                v_TuKhoa, qh.MaPhieu
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.MaDocGia
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.HoTen
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.TenSach
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.MaCuonSach
            ) > 0

            OR LOCATE(
                v_TuKhoa, ct.MaChiTiet
            ) > 0

            OR LOCATE(
                v_TuKhoa, cs.MaSach
            ) > 0

            OR LOCATE(
                v_TuKhoa,
                COALESCE(qh.SoDienThoai, '')
            ) > 0

            OR LOCATE(
                v_TuKhoa,
                COALESCE(dg.Email, '')
            ) > 0
        )

        AND (
            v_MaDocGia = ''
            OR qh.MaDocGia = v_MaDocGia
        )

        AND (
            v_MaPhieu = ''
            OR qh.MaPhieu = v_MaPhieu
        )

        AND qh.SoNgayQuaHan >= v_SoNgayQuaHanMin;

    SET v_TotalPages =
        CEIL(v_TongSoCuon / v_PageSize);

    -- ==============================================
    -- 5. Result Set 1: Thong ke va phan trang
    -- ==============================================

    SELECT
        v_TongSoCuon AS TongSoCuonQuaHan,
        v_TongSoPhieu AS TongSoPhieuQuaHan,
        v_TongSoDocGia AS TongSoDocGiaQuaHan,

        v_SoNgayLonNhat AS SoNgayQuaHanLonNhat,

        v_SoNgayTrungBinh
            AS SoNgayQuaHanTrungBinh,

        v_Page AS Page,
        v_PageSize AS PageSize,
        v_TotalPages AS TotalPages;

    -- ==============================================
    -- 6. Result Set 2: Danh sach sach qua han
    -- ==============================================

    SELECT
        ct.MaChiTiet,
        qh.MaPhieu,
        qh.MaDocGia,
        qh.HoTen AS TenDocGia,
        qh.SoDienThoai,
        dg.Email,
        cs.MaSach,
        qh.TenSach,
        qh.MaCuonSach,
        pm.NgayMuon,
        qh.HanTra,
        qh.SoNgayQuaHan

    FROM VW_SachQuaHan qh

    INNER JOIN DOCGIA dg
        ON dg.MaDocGia = qh.MaDocGia

    INNER JOIN PHIEUMUON pm
        ON pm.MaPhieu = qh.MaPhieu

    INNER JOIN CHITIETMUON ct
        ON ct.MaPhieu = qh.MaPhieu
        AND ct.MaCuonSach = qh.MaCuonSach

    INNER JOIN CUONSACH cs
        ON cs.MaCuonSach = qh.MaCuonSach

    WHERE
        (
            v_TuKhoa = ''

            OR LOCATE(
                v_TuKhoa, qh.MaPhieu
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.MaDocGia
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.HoTen
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.TenSach
            ) > 0

            OR LOCATE(
                v_TuKhoa, qh.MaCuonSach
            ) > 0

            OR LOCATE(
                v_TuKhoa, ct.MaChiTiet
            ) > 0

            OR LOCATE(
                v_TuKhoa, cs.MaSach
            ) > 0

            OR LOCATE(
                v_TuKhoa,
                COALESCE(qh.SoDienThoai, '')
            ) > 0

            OR LOCATE(
                v_TuKhoa,
                COALESCE(dg.Email, '')
            ) > 0
        )

        AND (
            v_MaDocGia = ''
            OR qh.MaDocGia = v_MaDocGia
        )

        AND (
            v_MaPhieu = ''
            OR qh.MaPhieu = v_MaPhieu
        )

        AND qh.SoNgayQuaHan >= v_SoNgayQuaHanMin

    ORDER BY
        qh.SoNgayQuaHan DESC,
        qh.HanTra ASC,
        qh.MaPhieu ASC,
        ct.MaChiTiet ASC

    LIMIT v_PageSize OFFSET v_Offset;

END$$

DELIMITER ;



SHOW CREATE PROCEDURE SP_DanhSachSachQuaHan;

SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_NAME = 'SP_DanhSachSachQuaHan';


SELECT
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DTD_IDENTIFIER
FROM information_schema.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
  AND SPECIFIC_NAME = 'SP_DanhSachSachQuaHan'
ORDER BY ORDINAL_POSITION;



#7A.9A.5.9 – Nhóm A: Kiểm tra tham số và dữ liệu mặc định
CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, NULL, NULL, NULL
);

CALL SP_DanhSachSachQuaHan(
    '   ', '', '   ', 1, 1, 10
);


CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 0, 1, 10
);
CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 0, 1, 10
);


CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, 0, 10
);
CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, -1, 10
);


CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, 1, 0
);


CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, 1, 101
);


#7A.9A.5.10 – Nhóm B: Kiểm thử tìm kiếm
CALL SP_DanhSachSachQuaHan(
    'MySQL', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'Lê Minh Cường', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'PM004', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'CS014', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'CT010', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'PM004', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'CS014', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'CT010', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    '0900000003', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'cuong@example.com', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'ZZ_NOT_FOUND', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    '%', NULL, NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    '_', NULL, NULL, 1, 1, 10
);


#7A.9A.5.11 – Nhóm C: Kiểm thử bộ lọc nghiệp vụ
CALL SP_DanhSachSachQuaHan(
    NULL, 'DG003', NULL, 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    NULL, NULL, 'PM005', 1, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 7, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 14, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 30, 1, 10
);

CALL SP_DanhSachSachQuaHan(
    'MySQL',
    'DG003',
    'PM003',
    14,
    1,
    10
);

CALL SP_DanhSachSachQuaHan(
    NULL, 'DG001', 'PM003', 1, 1, 10
);


#TC_QH_27 – Tích hợp SP_TraNhieuSach
CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, 1, 100
);


CALL SP_TraNhieuSach(
    'PM003',
    CURDATE(),
    JSON_ARRAY(
        JSON_OBJECT(
            'MaChiTiet', 'CT005',
            'TinhTrangLucTra', 'Tot'
        ),
        JSON_OBJECT(
            'MaChiTiet', 'CT006',
            'TinhTrangLucTra', 'HuHong'
        )
    )
);


CALL SP_DanhSachSachQuaHan(
    NULL, NULL, NULL, 1, 1, 100
);

CALL SP_DanhSachSachQuaHan(
    NULL, NULL, 'PM003', 1, 1, 10
);

CALL SP_ChiTietPhieuMuon('PM003');








#7A.9A.6.5 – Stored Procedure 1: SP_ThongKeTongQuan
USE QuanLyThuVienMini_Test;

-- ==================================================
-- 7A.9A.6 - STORED PROCEDURE THONG KE
-- SP01: SP_ThongKeTongQuan
-- ==================================================

DROP PROCEDURE IF EXISTS SP_ThongKeTongQuan;

DELIMITER $$

CREATE PROCEDURE SP_ThongKeTongQuan()
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    WITH TrangThaiCuonSach AS (
        SELECT
            cs.MaCuonSach,

            CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM CHITIETMUON ct
                    WHERE ct.MaCuonSach = cs.MaCuonSach
                      AND ct.NgayTra IS NULL
                )
                    THEN 'DangMuon'

                WHEN cs.TinhTrangVatLy = 'HuHong'
                    THEN 'HuHong'

                WHEN cs.TinhTrangVatLy = 'Mat'
                    THEN 'Mat'

                WHEN cs.TinhTrangVatLy = 'Tot'
                    THEN 'CoSan'

                ELSE 'Khac'
            END AS TrangThai

        FROM CUONSACH cs
    ),

    ThongKeCuonSach AS (
        SELECT
            COUNT(*) AS TongSoCuonSach,

            COUNT(
                CASE WHEN TrangThai = 'CoSan'
                     THEN 1 END
            ) AS SoCuonCoSan,

            COUNT(
                CASE WHEN TrangThai = 'DangMuon'
                     THEN 1 END
            ) AS SoCuonDangMuon,

            COUNT(
                CASE WHEN TrangThai = 'HuHong'
                     THEN 1 END
            ) AS SoCuonHuHong,

            COUNT(
                CASE WHEN TrangThai = 'Mat'
                     THEN 1 END
            ) AS SoCuonBiMat,

            COUNT(
                CASE WHEN TrangThai = 'Khac'
                     THEN 1 END
            ) AS SoCuonKhac

        FROM TrangThaiCuonSach
    ),

    ThongKeQuaHan AS (
        SELECT
            COUNT(*) AS SoCuonQuaHan,

            COUNT(DISTINCT MaPhieu)
                AS SoPhieuQuaHan,

            COUNT(DISTINCT MaDocGia)
                AS SoDocGiaQuaHan

        FROM VW_SachQuaHan
    ),

    ThongKeLuotMuonTra AS (
        SELECT
            COUNT(*) AS TongSoLuotMuon,

            COUNT(NgayTra) AS TongSoLuotTra

        FROM CHITIETMUON
    )

    SELECT
        (SELECT COUNT(*) FROM SACH)
            AS TongSoDauSach,

        tkcs.TongSoCuonSach,

        (SELECT COUNT(*) FROM DOCGIA)
            AS TongSoDocGia,

        (SELECT COUNT(*) FROM NHANVIEN)
            AS TongSoNhanVien,

        (SELECT COUNT(*) FROM TACGIA)
            AS TongSoTacGia,

        (SELECT COUNT(*) FROM THELOAI)
            AS TongSoTheLoai,

        (SELECT COUNT(*) FROM PHIEUMUON)
            AS TongSoPhieuMuon,

        tkmt.TongSoLuotMuon,
        tkmt.TongSoLuotTra,

        tkcs.SoCuonCoSan,
        tkcs.SoCuonDangMuon,
        tkcs.SoCuonHuHong,
        tkcs.SoCuonBiMat,

        tkqh.SoCuonQuaHan,
        tkqh.SoPhieuQuaHan,
        tkqh.SoDocGiaQuaHan,

        tkcs.SoCuonKhac

    FROM ThongKeCuonSach tkcs
    CROSS JOIN ThongKeQuaHan tkqh
    CROSS JOIN ThongKeLuotMuonTra tkmt;

END$$

DELIMITER ;


CALL SP_ThongKeTongQuan();




#7A.9A.6.6 – Stored Procedure 2: SP_ThongKeMuonTraTheoThoiGian
-- ==================================================
-- SP02: SP_ThongKeMuonTraTheoThoiGian
-- ==================================================

DROP PROCEDURE IF EXISTS SP_ThongKeMuonTraTheoThoiGian;

DELIMITER $$

CREATE PROCEDURE SP_ThongKeMuonTraTheoThoiGian(
    IN p_TuNgay DATE,
    IN p_DenNgay DATE,
    IN p_KieuThongKe VARCHAR(10)
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_KieuThongKe VARCHAR(10);
    DECLARE v_MocDau DATE;
    DECLARE v_MocCuoi DATE;
    DECLARE v_SoMoc INT;

    -- 1. Chuan hoa tham so

    SET v_KieuThongKe =
        UPPER(TRIM(COALESCE(p_KieuThongKe, 'THANG')));

    -- 2. Kiem tra tham so

    IF p_TuNgay IS NULL OR p_DenNgay IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK01: TuNgay va DenNgay la bat buoc';
    END IF;

    IF p_TuNgay > p_DenNgay THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK02: TuNgay khong duoc lon hon DenNgay';
    END IF;

    IF v_KieuThongKe NOT IN ('NGAY', 'THANG', 'NAM') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK03: Kieu thong ke khong hop le';
    END IF;

    -- 3. Xac dinh moc dau va moc cuoi

    CASE v_KieuThongKe

        WHEN 'NGAY' THEN
            SET v_MocDau = p_TuNgay;
            SET v_MocCuoi = p_DenNgay;

            SET v_SoMoc =
                DATEDIFF(v_MocCuoi, v_MocDau) + 1;

        WHEN 'THANG' THEN
            SET v_MocDau =
                DATE_SUB(
                    p_TuNgay,
                    INTERVAL (DAY(p_TuNgay) - 1) DAY
                );

            SET v_MocCuoi =
                DATE_SUB(
                    p_DenNgay,
                    INTERVAL (DAY(p_DenNgay) - 1) DAY
                );

            SET v_SoMoc =
                TIMESTAMPDIFF(
                    MONTH,
                    v_MocDau,
                    v_MocCuoi
                ) + 1;

        WHEN 'NAM' THEN
            SET v_MocDau =
                MAKEDATE(YEAR(p_TuNgay), 1);

            SET v_MocCuoi =
                MAKEDATE(YEAR(p_DenNgay), 1);

            SET v_SoMoc =
                YEAR(v_MocCuoi) -
                YEAR(v_MocDau) + 1;

    END CASE;

    IF v_SoMoc > 366 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK04: Chi cho phep toi da 366 moc thoi gian';
    END IF;

    -- 4. Tao chuoi thoi gian va thong ke

    WITH RECURSIVE MocThoiGian AS (

        SELECT
            v_MocDau AS Moc

        UNION ALL

        SELECT
            CAST(
                CASE v_KieuThongKe

                    WHEN 'NGAY' THEN
                        DATE_ADD(Moc, INTERVAL 1 DAY)

                    WHEN 'THANG' THEN
                        DATE_ADD(Moc, INTERVAL 1 MONTH)

                    WHEN 'NAM' THEN
                        DATE_ADD(Moc, INTERVAL 1 YEAR)

                END AS DATE
            )

        FROM MocThoiGian
        WHERE Moc < v_MocCuoi
    ),

    ThongKeMuon AS (
        SELECT
            CASE v_KieuThongKe

                WHEN 'NGAY' THEN
                    pm.NgayMuon

                WHEN 'THANG' THEN
                    DATE_SUB(
                        pm.NgayMuon,
                        INTERVAL (DAY(pm.NgayMuon) - 1) DAY
                    )

                WHEN 'NAM' THEN
                    MAKEDATE(YEAR(pm.NgayMuon), 1)

            END AS Moc,

            COUNT(DISTINCT pm.MaPhieu)
                AS SoPhieuMuon,

            COUNT(ct.MaChiTiet)
                AS SoLuotMuon

        FROM PHIEUMUON pm

        LEFT JOIN CHITIETMUON ct
            ON ct.MaPhieu = pm.MaPhieu

        WHERE pm.NgayMuon BETWEEN p_TuNgay AND p_DenNgay

        GROUP BY Moc
    ),

    ThongKeTra AS (
        SELECT
            CASE v_KieuThongKe

                WHEN 'NGAY' THEN
                    ct.NgayTra

                WHEN 'THANG' THEN
                    DATE_SUB(
                        ct.NgayTra,
                        INTERVAL (DAY(ct.NgayTra) - 1) DAY
                    )

                WHEN 'NAM' THEN
                    MAKEDATE(YEAR(ct.NgayTra), 1)

            END AS Moc,

            COUNT(*) AS SoLuotTra,

            COUNT(
                CASE
                    WHEN ct.NgayTra <= pm.HanTra
                    THEN 1
                END
            ) AS SoLuotTraDungHan,

            COUNT(
                CASE
                    WHEN ct.NgayTra > pm.HanTra
                    THEN 1
                END
            ) AS SoLuotTraTreHan

        FROM CHITIETMUON ct

        INNER JOIN PHIEUMUON pm
            ON pm.MaPhieu = ct.MaPhieu

        WHERE ct.NgayTra BETWEEN p_TuNgay AND p_DenNgay

        GROUP BY Moc
    )

    SELECT
        mtg.Moc AS MocThoiGian,

        CASE v_KieuThongKe

            WHEN 'NGAY' THEN
                DATE_FORMAT(mtg.Moc, '%d/%m/%Y')

            WHEN 'THANG' THEN
                DATE_FORMAT(mtg.Moc, '%m/%Y')

            WHEN 'NAM' THEN
                DATE_FORMAT(mtg.Moc, '%Y')

        END AS NhanThoiGian,

        COALESCE(tkm.SoPhieuMuon, 0)
            AS SoPhieuMuon,

        COALESCE(tkm.SoLuotMuon, 0)
            AS SoLuotMuon,

        COALESCE(tkt.SoLuotTra, 0)
            AS SoLuotTra,

        COALESCE(tkt.SoLuotTraDungHan, 0)
            AS SoLuotTraDungHan,

        COALESCE(tkt.SoLuotTraTreHan, 0)
            AS SoLuotTraTreHan

    FROM MocThoiGian mtg

    LEFT JOIN ThongKeMuon tkm
        ON tkm.Moc = mtg.Moc

    LEFT JOIN ThongKeTra tkt
        ON tkt.Moc = mtg.Moc

    ORDER BY mtg.Moc ASC;

END$$

DELIMITER ;


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-12-01',
    '2026-12-10',
    'Ngay'
);

CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-10-01',
    '2026-12-31',
    'Thang'
);

CALL SP_ThongKeMuonTraTheoThoiGian(
    '2024-01-01',
    '2026-12-31',
    'Nam'
);




#7A.9A.6.7 – Stored Procedure 3: SP_ThongKeSachMuonNhieuNhat
-- ==================================================
-- SP03: SP_ThongKeSachMuonNhieuNhat
-- ==================================================

DROP PROCEDURE IF EXISTS SP_ThongKeSachMuonNhieuNhat;

DELIMITER $$

CREATE PROCEDURE SP_ThongKeSachMuonNhieuNhat(
    IN p_TopN INT,
    IN p_TuNgay DATE,
    IN p_DenNgay DATE
)
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    DECLARE v_TopN INT;

    SET v_TopN = COALESCE(p_TopN, 5);

    -- 1. Kiem tra tham so

    IF v_TopN < 1 OR v_TopN > 100 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK05: TopN phai nam trong khoang 1-100';
    END IF;

    IF (
        p_TuNgay IS NULL AND p_DenNgay IS NOT NULL
    ) OR (
        p_TuNgay IS NOT NULL AND p_DenNgay IS NULL
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK06: Phai cung cap ca hai ngay hoac ca hai NULL';
    END IF;

    IF p_TuNgay IS NOT NULL
       AND p_TuNgay > p_DenNgay THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
            'TK07: TuNgay khong duoc lon hon DenNgay';

    END IF;

    -- 2. Thong ke luot muon

    WITH LuotMuon AS (

        -- Thong ke toan bo lich su

        SELECT
            vw.MaSach,
            vw.SoLuotMuon

        FROM VW_ThongKeLuotMuon vw

        WHERE p_TuNgay IS NULL
          AND p_DenNgay IS NULL
          AND vw.SoLuotMuon > 0

        UNION ALL

        -- Thong ke theo khoang thoi gian

        SELECT
            cs.MaSach,
            COUNT(ct.MaChiTiet) AS SoLuotMuon

        FROM CHITIETMUON ct

        INNER JOIN PHIEUMUON pm
            ON pm.MaPhieu = ct.MaPhieu

        INNER JOIN CUONSACH cs
            ON cs.MaCuonSach = ct.MaCuonSach

        WHERE p_TuNgay IS NOT NULL
          AND p_DenNgay IS NOT NULL
          AND pm.NgayMuon BETWEEN p_TuNgay AND p_DenNgay

        GROUP BY cs.MaSach
    ),

    XepHangSach AS (
        SELECT
            MaSach,
            SoLuotMuon,

            DENSE_RANK() OVER (
                ORDER BY SoLuotMuon DESC
            ) AS XepHang

        FROM LuotMuon
    ),

    ThongKeCuon AS (
        SELECT
            MaSach,
            COUNT(*) AS TongSoCuonSach

        FROM CUONSACH
        GROUP BY MaSach
    ),

    ThongKeCoSan AS (
        SELECT
            MaSach,
            COUNT(*) AS SoCuonCoSan

        FROM VW_SachCoSan
        GROUP BY MaSach
    )

    -- 3. Tra ve Top N dau sach

    SELECT
        xh.XepHang,
        s.MaSach,
        s.TenSach,
        tl.TenTheLoai,
        xh.SoLuotMuon,

        COALESCE(tkc.TongSoCuonSach, 0)
            AS TongSoCuonSach,

        COALESCE(tkcs.SoCuonCoSan, 0)
            AS SoCuonCoSan

    FROM XepHangSach xh

    INNER JOIN SACH s
        ON s.MaSach = xh.MaSach

    INNER JOIN THELOAI tl
        ON tl.MaTheLoai = s.MaTheLoai

    LEFT JOIN ThongKeCuon tkc
        ON tkc.MaSach = s.MaSach

    LEFT JOIN ThongKeCoSan tkcs
        ON tkcs.MaSach = s.MaSach

    ORDER BY
        xh.SoLuotMuon DESC,
        s.MaSach ASC

    LIMIT v_TopN;

END$$

DELIMITER ;


CALL SP_ThongKeSachMuonNhieuNhat(
    5, NULL, NULL
);

CALL SP_ThongKeSachMuonNhieuNhat(
    10,
    '2026-12-01',
    '2026-12-31'
);



#7A.9A.6.8 – Stored Procedure 4: SP_ThongKeTheoTheLoai
-- ==================================================
-- SP04: SP_ThongKeTheoTheLoai
-- ==================================================

DROP PROCEDURE IF EXISTS SP_ThongKeTheoTheLoai;

DELIMITER $$

CREATE PROCEDURE SP_ThongKeTheoTheLoai()
READS SQL DATA
SQL SECURITY INVOKER
BEGIN

    WITH ThongKeDauSach AS (
        SELECT
            MaTheLoai,
            COUNT(*) AS SoDauSach

        FROM SACH
        GROUP BY MaTheLoai
    ),

    TrangThaiCuonSach AS (
        SELECT
            s.MaTheLoai,
            cs.MaCuonSach,

            CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM CHITIETMUON ct
                    WHERE ct.MaCuonSach = cs.MaCuonSach
                      AND ct.NgayTra IS NULL
                )
                    THEN 'DangMuon'

                WHEN cs.TinhTrangVatLy = 'HuHong'
                    THEN 'HuHong'

                WHEN cs.TinhTrangVatLy = 'Mat'
                    THEN 'Mat'

                WHEN cs.TinhTrangVatLy = 'Tot'
                    THEN 'CoSan'

                ELSE 'Khac'

            END AS TrangThai

        FROM CUONSACH cs

        INNER JOIN SACH s
            ON s.MaSach = cs.MaSach
    ),

    ThongKeCuonSach AS (
        SELECT
            MaTheLoai,

            COUNT(*) AS TongSoCuonSach,

            COUNT(
                CASE WHEN TrangThai = 'CoSan'
                     THEN 1 END
            ) AS SoCuonCoSan,

            COUNT(
                CASE WHEN TrangThai = 'DangMuon'
                     THEN 1 END
            ) AS SoCuonDangMuon,

            COUNT(
                CASE WHEN TrangThai = 'HuHong'
                     THEN 1 END
            ) AS SoCuonHuHong,

            COUNT(
                CASE WHEN TrangThai = 'Mat'
                     THEN 1 END
            ) AS SoCuonBiMat,

            COUNT(
                CASE WHEN TrangThai = 'Khac'
                     THEN 1 END
            ) AS SoCuonKhac

        FROM TrangThaiCuonSach
        GROUP BY MaTheLoai
    ),

    ThongKeMuonTra AS (
        SELECT
            s.MaTheLoai,

            COUNT(ct.MaChiTiet)
                AS TongSoLuotMuon,

            COUNT(ct.NgayTra)
                AS TongSoLuotTra

        FROM SACH s

        INNER JOIN CUONSACH cs
            ON cs.MaSach = s.MaSach

        INNER JOIN CHITIETMUON ct
            ON ct.MaCuonSach = cs.MaCuonSach

        GROUP BY s.MaTheLoai
    ),

    ThongKeQuaHan AS (
        SELECT
            s.MaTheLoai,

            COUNT(*) AS SoCuonQuaHan

        FROM VW_SachQuaHan qh

        INNER JOIN CUONSACH cs
            ON cs.MaCuonSach = qh.MaCuonSach

        INNER JOIN SACH s
            ON s.MaSach = cs.MaSach

        GROUP BY s.MaTheLoai
    ),

    KetQua AS (
        SELECT
            tl.MaTheLoai,
            tl.TenTheLoai,

            COALESCE(tkds.SoDauSach, 0)
                AS SoDauSach,

            COALESCE(tkcs.TongSoCuonSach, 0)
                AS TongSoCuonSach,

            COALESCE(tkcs.SoCuonCoSan, 0)
                AS SoCuonCoSan,

            COALESCE(tkcs.SoCuonDangMuon, 0)
                AS SoCuonDangMuon,

            COALESCE(tkqh.SoCuonQuaHan, 0)
                AS SoCuonQuaHan,

            COALESCE(tkcs.SoCuonHuHong, 0)
                AS SoCuonHuHong,

            COALESCE(tkcs.SoCuonBiMat, 0)
                AS SoCuonBiMat,

            COALESCE(tkcs.SoCuonKhac, 0)
                AS SoCuonKhac,

            COALESCE(tkmt.TongSoLuotMuon, 0)
                AS TongSoLuotMuon,

            COALESCE(tkmt.TongSoLuotTra, 0)
                AS TongSoLuotTra

        FROM THELOAI tl

        LEFT JOIN ThongKeDauSach tkds
            ON tkds.MaTheLoai = tl.MaTheLoai

        LEFT JOIN ThongKeCuonSach tkcs
            ON tkcs.MaTheLoai = tl.MaTheLoai

        LEFT JOIN ThongKeMuonTra tkmt
            ON tkmt.MaTheLoai = tl.MaTheLoai

        LEFT JOIN ThongKeQuaHan tkqh
            ON tkqh.MaTheLoai = tl.MaTheLoai
    )

    SELECT
        KetQua.*,

        COALESCE(
            ROUND(
                TongSoLuotMuon * 100.0 /
                NULLIF(
                    SUM(TongSoLuotMuon) OVER (),
                    0
                ),
                2
            ),
            0
        ) AS TyLeLuotMuon

    FROM KetQua

    ORDER BY
        TongSoLuotMuon DESC,
        MaTheLoai ASC;

END$$

DELIMITER ;

CALL SP_ThongKeTheoTheLoai();






SELECT
    ROUTINE_NAME,
    ROUTINE_TYPE,
    SQL_DATA_ACCESS,
    SECURITY_TYPE
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
  AND ROUTINE_NAME IN (
      'SP_ThongKeTongQuan',
      'SP_ThongKeMuonTraTheoThoiGian',
      'SP_ThongKeSachMuonNhieuNhat',
      'SP_ThongKeTheoTheLoai'
  )
ORDER BY ROUTINE_NAME;

SELECT
    SPECIFIC_NAME,
    ORDINAL_POSITION,
    PARAMETER_MODE,
    PARAMETER_NAME,
    DTD_IDENTIFIER
FROM information_schema.PARAMETERS
WHERE SPECIFIC_SCHEMA = DATABASE()
  AND SPECIFIC_NAME IN (
      'SP_ThongKeTongQuan',
      'SP_ThongKeMuonTraTheoThoiGian',
      'SP_ThongKeSachMuonNhieuNhat',
      'SP_ThongKeTheoTheLoai'
  )
ORDER BY
    SPECIFIC_NAME,
    ORDINAL_POSITION;


SELECT
    ROUTINE_TYPE,
    COUNT(*) AS Total
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
GROUP BY ROUTINE_TYPE;





#7A.9A.6.11 – Nhóm A: Kiểm thử SP_ThongKeTongQuan
CALL SP_ThongKeTongQuan();

SELECT
    (SELECT COUNT(*) FROM SACH)
        AS TongSoDauSach,

    (SELECT COUNT(*) FROM CUONSACH)
        AS TongSoCuonSach,

    (SELECT COUNT(*) FROM DOCGIA)
        AS TongSoDocGia,

    (SELECT COUNT(*) FROM NHANVIEN)
        AS TongSoNhanVien,

    (SELECT COUNT(*) FROM TACGIA)
        AS TongSoTacGia,

    (SELECT COUNT(*) FROM THELOAI)
        AS TongSoTheLoai;


SELECT
    (SELECT COUNT(*) FROM PHIEUMUON)
        AS TongSoPhieuMuon,

    COUNT(*) AS TongSoLuotMuon,

    COUNT(NgayTra) AS TongSoLuotTra,

    COUNT(*) - COUNT(NgayTra)
        AS SoLuotDangMuon

FROM CHITIETMUON;



SELECT COUNT(*) AS SoCuonCoSan
FROM VW_SachCoSan;

SELECT
    COALESCE(
        SUM(FN_SoCuonSachCoSan(MaSach)),
        0
    ) AS SoCuonCoSan
FROM SACH;


SELECT
    FN_TrangThaiCuonSach(MaCuonSach)
        AS TrangThai,

    COUNT(*) AS SoLuong

FROM CUONSACH
GROUP BY TrangThai;


SELECT
    COUNT(*) AS SoCuonQuaHan,

    COUNT(DISTINCT MaPhieu)
        AS SoPhieuQuaHan,

    COUNT(DISTINCT MaDocGia)
        AS SoDocGiaQuaHan

FROM VW_SachQuaHan;


START TRANSACTION;

INSERT INTO THELOAI (
    MaTheLoai,
    TenTheLoai,
    MoTa
)
VALUES (
    'TLTK001',
    'The loai kiem thu thong ke',
    'Du lieu kiem thu'
);

CALL SP_ThongKeTongQuan();

ROLLBACK;

CALL SP_ThongKeTongQuan();



#7A.9A.6.12 – Nhóm B: Kiểm thử SP_ThongKeMuonTraTheoThoiGian
CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-12-01',
    '2026-12-10',
    'Ngay'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-10-01',
    '2026-12-31',
    'Thang'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2024-01-01',
    '2026-12-31',
    'Nam'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2025-01-01',
    '2025-01-07',
    'Ngay'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-11-15',
    '2026-12-05',
    'Thang'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-12-06',
    '2026-12-06',
    'Ngay'
);



CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-12-31',
    '2026-01-01',
    'Thang'
);


CALL SP_ThongKeMuonTraTheoThoiGian(
    '2026-01-01',
    '2026-12-31',
    'Tuan'
);




#7A.9A.6.13 – Nhóm C: Kiểm thử SP_ThongKeSachMuonNhieuNhat
CALL SP_ThongKeSachMuonNhieuNhat(
    NULL, NULL, NULL
);


CALL SP_ThongKeSachMuonNhieuNhat(
    3, NULL, NULL
);




#7A.9A.6.14 – Nhóm D: Kiểm thử SP_ThongKeTheoTheLoai
CALL SP_ThongKeTheoTheLoai();


SELECT
    tl.MaTheLoai,
    tl.TenTheLoai
FROM THELOAI tl
WHERE NOT EXISTS (
    SELECT 1
    FROM SACH s
    WHERE s.MaTheLoai = tl.MaTheLoai
);