
document.addEventListener("DOMContentLoaded", function () {

    // ==================================
    // 1. ĐỌC DỮ LIỆU TỪ FLASK
    // ==================================

    const dataElement = document.getElementById(
        "dashboardData"
    );

    if (!dataElement) {
        return;
    }

    // Kiểm tra Chart.js đã được tải
    if (typeof Chart === "undefined") {

        console.error(
            "Không thể tải thư viện Chart.js"
        );

        document.querySelectorAll(
            ".chart-container"
        ).forEach(function (container) {

            container.textContent =
                "Không thể tải biểu đồ. "
                + "Vui lòng kiểm tra kết nối Internet.";

        });

        return;
    }

    const data = JSON.parse(
        dataElement.textContent
    );


    // ==================================
    // 2. CẤU HÌNH CHUNG
    // ==================================

    Chart.defaults.font.family =
        "Arial, Helvetica, sans-serif";

    Chart.defaults.font.size = 12;

    Chart.defaults.color = "#64748b";


    // ==================================
    // 3. BIỂU ĐỒ TÌNH TRẠNG CUỐN SÁCH
    // ==================================

    const statusCanvas = document.getElementById(
        "bookStatusChart"
    );

    if (statusCanvas) {

        new Chart(statusCanvas, {

            type: "doughnut",

            data: {

                labels: data.status.labels,

                datasets: [{

                    data: data.status.values,

                    backgroundColor: [
                        "#16a34a",
                        "#f59e0b",
                        "#94a3b8"
                    ],

                    borderColor: "#ffffff",

                    borderWidth: 3,

                    hoverOffset: 8

                }]

            },

            options: {

                responsive: true,

                maintainAspectRatio: false,

                cutout: "68%",

                plugins: {

                    legend: {

                        position: "bottom",

                        labels: {

                            usePointStyle: true,

                            padding: 18

                        }

                    },

                    tooltip: {

                        callbacks: {

                            label: function (context) {

                                const value = context.raw;

                                const total =
                                    context.dataset.data.reduce(
                                        (sum, item) => sum + item,
                                        0
                                    );

                                const percent = total > 0
                                    ? (value / total * 100).toFixed(1)
                                    : "0.0";

                                return (
                                    context.label
                                    + ": "
                                    + value
                                    + " cuốn ("
                                    + percent
                                    + "%)"
                                );

                            }

                        }

                    }

                }

            }

        });

    }


    // ==================================
    // 4. BIỂU ĐỒ TOP 5 ĐẦU SÁCH
    // ==================================

    const topBooksCanvas = document.getElementById(
        "topBooksChart"
    );

    if (topBooksCanvas) {

        new Chart(topBooksCanvas, {

            type: "bar",

            data: {

                labels: data.topBooks.labels,

                datasets: [{

                    label: "Lượt mượn",

                    data: data.topBooks.values,

                    backgroundColor: "#3b82f6",

                    hoverBackgroundColor: "#2563eb",

                    borderRadius: 5,

                    maxBarThickness: 35

                }]

            },

            options: {

                indexAxis: "y",

                responsive: true,

                maintainAspectRatio: false,

                plugins: {

                    legend: {
                        display: false
                    }

                },

                scales: {

                    x: {

                        beginAtZero: true,

                        ticks: {
                            precision: 0
                        },

                        grid: {
                            color: "#e2e8f0"
                        }

                    },

                    y: {

                        grid: {
                            display: false
                        }

                    }

                }

            }

        });

    }


    // ==================================
    // 5. BIỂU ĐỒ LƯỢT MƯỢN THEO THÁNG
    // ==================================

    const monthlyCanvas = document.getElementById(
        "monthlyLoansChart"
    );

    if (monthlyCanvas) {

        new Chart(monthlyCanvas, {

            type: "line",

            data: {

                labels: data.monthly.labels,

                datasets: [{

                    label: "Lượt mượn",

                    data: data.monthly.values,

                    borderColor: "#2563eb",

                    backgroundColor:
                        "rgba(37, 99, 235, 0.12)",

                    borderWidth: 2,

                    fill: true,

                    tension: 0.3,

                    pointRadius: 4,

                    pointHoverRadius: 6,

                    pointBackgroundColor: "#2563eb"

                }]

            },

            options: {

                responsive: true,

                maintainAspectRatio: false,

                interaction: {

                    mode: "index",

                    intersect: false

                },

                plugins: {

                    legend: {
                        display: false
                    }

                },

                scales: {

                    y: {

                        beginAtZero: true,

                        ticks: {
                            precision: 0
                        },

                        grid: {
                            color: "#e2e8f0"
                        }

                    },

                    x: {

                        grid: {
                            display: false
                        }

                    }

                }

            }

        });

    }

});
