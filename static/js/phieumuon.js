"use strict";

document.addEventListener("DOMContentLoaded", function () {

    const filterForm = document.getElementById(
        "loan-filter-form"
    );

    const fromDate = document.getElementById(
        "loan-from-date"
    );

    const toDate = document.getElementById(
        "loan-to-date"
    );

    const keyword = document.getElementById(
        "loan-keyword"
    );


    if (!filterForm || !fromDate || !toDate) {
        return;
    }


    /**
     * Kiểm tra khoảng ngày mượn.
     */
    function validateDateRange() {

        const from = fromDate.value;
        const to = toDate.value;

        let isValid = true;


        if (from && to && from > to) {

            toDate.setCustomValidity(
                "Đến ngày không được nhỏ hơn từ ngày."
            );

            toDate.classList.add("is-invalid");

            isValid = false;

        } else {

            toDate.setCustomValidity("");

            toDate.classList.remove("is-invalid");

        }


        return isValid;

    }


    // Kiểm tra khi thay đổi ngày.
    fromDate.addEventListener(
        "input",
        validateDateRange
    );

    toDate.addEventListener(
        "input",
        validateDateRange
    );


    // Kiểm tra khi gửi Form.
    filterForm.addEventListener(
        "submit",
        function (event) {

            if (keyword) {

                keyword.value = keyword.value.trim();

            }


            const isValid = validateDateRange();


            if (!isValid) {

                event.preventDefault();

                toDate.reportValidity();

                toDate.focus();

            }

        }
    );


    // Kiểm tra dữ liệu được tải từ URL.
    validateDateRange();

});