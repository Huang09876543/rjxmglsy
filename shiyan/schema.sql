-- ============================================================
-- 校园小额助学互助金管理平台 — 数据库脚本（MySQL 8.0+）
-- 数据库：MySQL 8.0+  字符集：utf8mb4
-- ============================================================

-- ---------- 1. 建库 ----------
DROP DATABASE IF EXISTS school_mutual_aid;
CREATE DATABASE school_mutual_aid
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;
USE school_mutual_aid;

SET FOREIGN_KEY_CHECKS = 0;

-- ---------- 2. 学生账号 ----------
CREATE TABLE student (
  student_id    CHAR(8)      NOT NULL COMMENT '学号，形如 20260001',
  name          VARCHAR(32)  NOT NULL COMMENT '姓名',
  password      VARCHAR(255) NOT NULL COMMENT '密码（bcrypt 加密）',
  college       VARCHAR(64)  NOT NULL COMMENT '学院，如 计算机学院',
  major         VARCHAR(64)  NOT NULL COMMENT '专业，如 软件工程',
  grade         VARCHAR(16)  NOT NULL COMMENT '年级，如 2024 级',
  phone         VARCHAR(16)  DEFAULT NULL COMMENT '手机号',
  email         VARCHAR(64)  DEFAULT NULL COMMENT '电子邮箱',
  id_card       CHAR(18)     DEFAULT NULL COMMENT '身份证号（加密存储）',
  campus_card_no VARCHAR(32) DEFAULT NULL COMMENT '绑定校园卡号（原型中出现尾号 6621）',
  verify_status ENUM('未认证','认证中','已认证','认证未通过') NOT NULL DEFAULT '未认证' COMMENT '学籍认证状态',
  credit_limit  DECIMAL(10,2) NOT NULL DEFAULT 3000.00 COMMENT '互助金额度上限（元）',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (student_id),
  UNIQUE KEY uk_id_card (id_card),
  KEY idx_college (college)
) ENGINE=InnoDB COMMENT='学生账号';

-- ---------- 3. 管理员用户 ----------
-- 角色有两类：辅导员 / 学工管理员
CREATE TABLE admin_user (
  admin_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  account    VARCHAR(32)  NOT NULL COMMENT '登录账号',
  password   VARCHAR(255) NOT NULL COMMENT '密码（bcrypt 加密）',
  name       VARCHAR(32)  NOT NULL COMMENT '姓名，如 王老师 / 辅导员A / 学工管理员B',
  role       ENUM('辅导员','学工管理员','系统管理员') NOT NULL COMMENT '角色',
  college    VARCHAR(64)  DEFAULT NULL COMMENT '所属学院（学工管理员可空）',
  created_at DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (admin_id),
  UNIQUE KEY uk_account (account)
) ENGINE=InnoDB COMMENT='管理员用户';

-- ---------- 4. 互助金申请 ----------
-- 审批流程：待初审 → 待复审 → 已通过/已驳回 → 已公示 → 已放款 → 已完成
CREATE TABLE aid_application (
  app_no            CHAR(12)      NOT NULL COMMENT '申请编号，形如 SQ202610001',
  student_id        CHAR(8)       NOT NULL COMMENT '学号',
  amount            DECIMAL(10,2) NOT NULL COMMENT '申请金额（500~5000 元）',
  months            TINYINT       NOT NULL COMMENT '分期月数：3 / 6 / 12',
  reason            VARCHAR(500)  DEFAULT NULL COMMENT '困难情况说明（原型限 200 字）',
  materials         JSON          DEFAULT NULL COMMENT '佐证材料文件路径数组',
  status            ENUM('待初审','待复审','已通过','已驳回','已公示','已放款','还款中','已结清') NOT NULL DEFAULT '待初审',
  first_audit_result ENUM('通过','驳回',NULL) DEFAULT NULL COMMENT '辅导员初审结果',
  first_audit_note  VARCHAR(500)  DEFAULT NULL COMMENT '辅导员初审意见',
  first_auditor_id  INT UNSIGNED  DEFAULT NULL COMMENT '辅导员初审人 ID',
  first_audit_at    DATETIME      DEFAULT NULL COMMENT '辅导员初审时间',
  second_audit_result ENUM('通过','驳回',NULL) DEFAULT NULL COMMENT '学工复审结果',
  second_audit_note VARCHAR(500)  DEFAULT NULL COMMENT '学工复审意见',
  second_auditor_id INT UNSIGNED  DEFAULT NULL COMMENT '学工复审人 ID',
  second_audit_at   DATETIME      DEFAULT NULL COMMENT '学工复审时间',
  submitted_at      DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '学生提交时间',
  public_at         DATETIME      DEFAULT NULL COMMENT '公示时间',
  PRIMARY KEY (app_no),
  KEY idx_student (student_id),
  KEY idx_status (status),
  KEY idx_submitted (submitted_at),
  CONSTRAINT fk_app_student  FOREIGN KEY (student_id)        REFERENCES student    (student_id),
  CONSTRAINT fk_app_auditor1 FOREIGN KEY (first_auditor_id)  REFERENCES admin_user (admin_id),
  CONSTRAINT fk_app_auditor2 FOREIGN KEY (second_auditor_id) REFERENCES admin_user (admin_id)
) ENGINE=InnoDB COMMENT='互助金申请';

-- ---------- 5. 资金发放台账 ----------
CREATE TABLE loan_record (
  flow_no          CHAR(14)      NOT NULL COMMENT '发放流水号，形如 FK202610001',
  app_no           CHAR(12)      NOT NULL COMMENT '关联申请编号',
  student_id       CHAR(8)       NOT NULL COMMENT '学号（冗余方便查询）',
  disburse_amount  DECIMAL(10,2) NOT NULL COMMENT '发放金额',
  disburse_at      DATETIME      NOT NULL COMMENT '发放时间',
  recovered_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '已收回金额',
  is_overdue       TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '是否逾期（0 否 / 1 是）',
  overdue_days     INT           NOT NULL DEFAULT 0 COMMENT '逾期天数',
  remark           VARCHAR(200)  DEFAULT NULL COMMENT '备注',
  PRIMARY KEY (flow_no),
  KEY idx_app (app_no),
  KEY idx_student (student_id),
  KEY idx_overdue (is_overdue),
  CONSTRAINT fk_loan_app    FOREIGN KEY (app_no)     REFERENCES aid_application (app_no),
  CONSTRAINT fk_loan_student FOREIGN KEY (student_id) REFERENCES student       (student_id)
) ENGINE=InnoDB COMMENT='资金发放台账';

-- ---------- 6. 还款计划 ----------
CREATE TABLE repay_plan (
  plan_no        CHAR(14)      NOT NULL COMMENT '还款计划编号，形如 RP202610001',
  flow_no        CHAR(14)      NOT NULL COMMENT '关联发放流水号',
  app_no         CHAR(12)      NOT NULL COMMENT '关联申请编号（冗余方便查询）',
  student_id     CHAR(8)       NOT NULL COMMENT '学号（冗余方便查询）',
  total_amount   DECIMAL(10,2) NOT NULL COMMENT '总金额',
  total_periods  TINYINT       NOT NULL COMMENT '总期数（与分期月数一致）',
  monthly_amount DECIMAL(10,2) NOT NULL COMMENT '每月应还',
  repay_day      TINYINT       NOT NULL COMMENT '每月还款日（1~31）',
  status         ENUM('还款中','已结清','已逾期') NOT NULL DEFAULT '还款中',
  created_at     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (plan_no),
  KEY idx_flow (flow_no),
  KEY idx_student (student_id),
  KEY idx_status (status),
  CONSTRAINT fk_plan_flow  FOREIGN KEY (flow_no)   REFERENCES loan_record    (flow_no),
  CONSTRAINT fk_plan_app   FOREIGN KEY (app_no)    REFERENCES aid_application (app_no)
) ENGINE=InnoDB COMMENT='还款计划';

-- ---------- 7. 还款记录 ----------
CREATE TABLE repay_record (
  repay_id        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  plan_no         CHAR(14)      NOT NULL COMMENT '还款计划编号',
  period_no       TINYINT       NOT NULL COMMENT '第几期',
  expected_amount DECIMAL(10,2) NOT NULL COMMENT '本期应还金额',
  actual_amount   DECIMAL(10,2) NOT NULL DEFAULT 0.00 COMMENT '实还金额',
  due_date        DATE          NOT NULL COMMENT '本期到期日',
  repay_at        DATETIME      DEFAULT NULL COMMENT '实际还款时间',
  method          ENUM('校园卡扣','手动支付') DEFAULT '校园卡扣',
  is_overdue      TINYINT(1)    NOT NULL DEFAULT 0 COMMENT '是否逾期',
  status          ENUM('待还','已还','逾期','已减免') NOT NULL DEFAULT '待还',
  PRIMARY KEY (repay_id),
  KEY idx_plan (plan_no),
  KEY idx_student_due (due_date),
  CONSTRAINT fk_repay_plan FOREIGN KEY (plan_no) REFERENCES repay_plan (plan_no)
) ENGINE=InnoDB COMMENT='还款记录';

-- ---------- 8. 消息通知 ----------
CREATE TABLE notification (
  notif_id    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  student_id  CHAR(8)         NOT NULL COMMENT '接收人学号',
  type        ENUM('approval','loan','repay','system','verify') NOT NULL COMMENT '通知类型',
  title       VARCHAR(64)     NOT NULL COMMENT '标题',
  content     VARCHAR(500)    NOT NULL COMMENT '正文',
  ref_id      VARCHAR(32)     DEFAULT NULL COMMENT '关联业务 ID（申请编号 / 流水号等）',
  is_read     TINYINT(1)      NOT NULL DEFAULT 0 COMMENT '是否已读',
  created_at  DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (notif_id),
  KEY idx_student_read (student_id, is_read),
  KEY idx_created (created_at)
) ENGINE=InnoDB COMMENT='消息通知';

-- ---------- 9. 系统操作日志 ----------
CREATE TABLE operate_log (
  log_no        CHAR(16)    NOT NULL COMMENT '日志编号，形如 LG202610260001',
  operator_name VARCHAR(32) NOT NULL COMMENT '操作人姓名（冗余，避免管理员删除后日志丢失）',
  operator_role VARCHAR(16) NOT NULL COMMENT '操作人角色（辅导员 / 学工管理员 / 学生 / 系统）',
  operator_id   INT UNSIGNED DEFAULT NULL COMMENT '操作人管理员 ID（学生操作为 NULL）',
  action        VARCHAR(32) NOT NULL COMMENT '操作类型：登录 / 初审 / 复审 / 放款 / 还款 / 修改资料 / 公示 等',
  content       VARCHAR(500) NOT NULL COMMENT '日志内容',
  ref_id        VARCHAR(32) DEFAULT NULL COMMENT '关联业务 ID',
  ip_address    VARCHAR(48) DEFAULT NULL COMMENT '操作 IP',
  operate_at    DATETIME   NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (log_no),
  KEY idx_operator (operator_id),
  KEY idx_action (action),
  KEY idx_operate_at (operate_at)
) ENGINE=InnoDB COMMENT='系统操作日志';

SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================
-- 初始化数据（与原型页面中的样例数据对齐）
-- ============================================================

-- 学生账号（密码 bcrypt('123456')）
INSERT INTO student VALUES
('20260001','张同学','$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy','计算机学院','软件工程','2024 级','13800138000','zhang@example.com',NULL,'6621','已认证',3000.00,NOW(),NOW()),
('20260002','李同学','$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy','经管学院','财务管理','2024 级','13800138001','li@example.com',NULL,'5532','已认证',3000.00,NOW(),NOW()),
('20260003','王同学','$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy','外国语学院','英语','2024 级','13800138002','wang@example.com',NULL,'9901','已认证',3000.00,NOW(),NOW()),
('20260004','赵同学','$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy','机械工程学院','机械设计','2024 级','13800138003','zhao@example.com',NULL,'2287','已认证',3000.00,NOW(),NOW()),
('20260005','刘同学','$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy','计算机学院','软件工程','2024 级','13800138004','liu@example.com',NULL,'7711','已认证',3000.00,NOW(),NOW());

-- 管理员（密码 bcrypt('admin123')）
INSERT INTO admin_user VALUES
(1,'wteacher','$2a$10$w7xXf3aNQoL5Gj9P5L6v8eX9R6k6k8k9kK2kK3kK4kK5kK6kK7kK8','王老师','辅导员','计算机学院',NOW()),
(2,'counselorA','$2a$10$w7xXf3aNQoL5Gj9P5L6v8eX9R6k6k8k9kK2kK3kK4kK5kK6kK7kK8','辅导员A','辅导员','经管学院',NOW()),
(3,'counselorC','$2a$10$w7xXf3aNQoL5Gj9P5L6v8eX9R6k6k8k9kK2kK3kK4kK5kK6kK7kK8','辅导员C','辅导员','机械工程学院',NOW()),
(4,'sworkB','$2a$10$w7xXf3aNQoL5Gj9P5L6v8eX9R6k6k8k9kK2kK3kK4kK5kK6kK7kK8','学工管理员B','学工管理员',NULL,NOW()),
(5,'admin','$2a$10$w7xXf3aNQoL5Gj9P5L6v8eX9R6k6k8k9kK2kK3kK4kK5kK6kK7kK8','系统管理员','系统管理员',NULL,NOW());

-- 申请记录（audit-list / apply-status 表格数据）
INSERT INTO aid_application VALUES
('SQ202610001','20260001',2000.00,6,'家庭经济困难，父亲务农收入低，本学期需支付实习相关交通费用','["family_cert.jpg"]','还款中','通过','情况属实，同意发放',1,'2026-10-20 10:30','通过','材料齐全，同意放款',4,'2026-10-22 09:00','2026-10-19 09:20','2026-10-23 09:00'),
('SQ202610002','20260002',1500.00,6,'母亲重病住院，需垫付部分治疗费','["hospital.pdf"]','待复审','通过','同意初审',2,'2026-10-25 14:00',NULL,NULL,NULL,'2026-10-24 08:40',NULL),
('SQ202610003','20260003',3000.00,12,'家庭多子女同时在读，经济压力较大','["income_proof.pdf"]','已通过','通过','困难情况属实',1,'2026-10-26 11:00','通过','同意放款',4,'2026-10-26 15:00','2026-10-25 09:30','2026-10-27 09:00'),
('SQ202610004','20260004',800.00,3,'突发生活费缺口','["statement.pdf"]','已驳回','驳回','佐证材料不完整，请补充收入证明后重新申请',3,'2026-10-20 16:00','驳回','同意辅导员意见',4,'2026-10-21 09:30','2026-10-18 14:10',NULL),
('SQ202610005','20260005',2500.00,6,'家庭遭遇自然灾害，经济受损','["disaster.pdf"]','待初审',NULL,NULL,NULL,NULL,NULL,NULL,'2026-10-27 10:00',NULL);

-- 发放台账（fund-account 表格数据）
INSERT INTO loan_record VALUES
('FK202610001','SQ202610001','20260001',2000.00,'2026-10-22 09:15',667.00,0,0,'首笔放款'),
('FK202610002','SQ202610003','20260003',3000.00,'2026-10-27 09:10',0.00,0,0,'首笔放款'),
('FK202609008','SQ202609008','20260001',800.00,'2026-09-12 10:00',800.00,0,0,'去年申请结清'),
('FK202608003','SQ202608003','20260004',1200.00,'2026-08-05 11:20',600.00,1,3,'已逾期 3 天'),
('FK202607006','SQ202607006','20260002',1500.00,'2026-07-15 09:05',1500.00,0,0,'去年申请结清'),
('FK202606009','SQ202606009','20260005',3100.00,'2026-06-18 14:00',1659.00,0,0,'还款中');

-- 还款计划
INSERT INTO repay_plan VALUES
('RP202610001','FK202610001','SQ202610001','20260001',2000.00,6,334,15,'还款中','2026-10-22 09:20'),
('RP202610002','FK202610002','SQ202610003','20260003',3000.00,12,250,20,'还款中','2026-10-27 09:20');

-- 还款记录（repay-record 表格数据）
INSERT INTO repay_record VALUES
(1,'RP202610001',1,333.00,333.00,'2026-10-15','2026-10-15 16:42','校园卡扣',0,'已还'),
(2,'RP202610001',2,334.00,0.00,'2026-11-15',NULL,'校园卡扣',0,'待还'),
(3,'RP202610001',3,334.00,0.00,'2026-12-15',NULL,'校园卡扣',0,'待还'),
(4,'RP202610001',4,334.00,0.00,'2027-01-15',NULL,'校园卡扣',0,'待还'),
(5,'RP202610001',5,334.00,0.00,'2027-02-15',NULL,'校园卡扣',0,'待还'),
(6,'RP202610001',6,331.00,0.00,'2027-03-15',NULL,'校园卡扣',0,'待还');

-- 消息通知（notice-list 6 条样例）
INSERT INTO notification VALUES
(1,'20260001','approval','审批结果通知','你提交的互助金申请 SQ202610001 已通过辅导员审批，进入学生工作部复审环节。','SQ202610001',0,'2026-10-24 14:30'),
(2,'20260001','loan','放款到账通知','互助金 ¥2,000 已发放至你绑定的校园卡账户（尾号 6621），请注意查收。','FK202610001',0,'2026-10-22 09:15'),
(3,'20260001','repay','还款提醒','第 2 期还款 ¥334 将于 2026-11-15 到期，请提前安排好资金。','RP202610001',1,'2026-10-20 18:00'),
(4,'20260001','approval','申请受理通知','你的互助金申请 SQ202610001 已受理，进入辅导员初审环节。','SQ202610001',1,'2026-10-19 10:26'),
(5,'20260001','repay','还款完成通知','第 1 期还款 ¥333 已完成，感谢按时还款。','RP202610001',1,'2026-10-15 16:42'),
(6,'20260001','verify','学籍认证通过','学籍信息与家庭情况认证已审核通过，可申请互助金额度上限为 ¥3,000。',NULL,1,'2026-10-12 09:08');

-- 系统操作日志（log-page 表格数据）
INSERT INTO operate_log VALUES
('LG202610260001','辅导员A','辅导员',2,'初审','审批申请 SQ202610001，结果：通过','SQ202610001','10.0.0.8','2026-10-26 14:30'),
('LG202610260002','学工管理员B','学工管理员',4,'复审','审批申请 SQ202610002，结果：通过','SQ202610002','10.0.0.9','2026-10-26 15:10'),
('LG202610200003','辅导员C','辅导员',3,'初审','审批申请 SQ202610004，结果：驳回','SQ202610004','10.0.0.10','2026-10-20 16:00'),
('LG202610220004','学工管理员B','学工管理员',4,'放款','发放互助金 ¥2,000 至申请 SQ202610001','FK202610001','10.0.0.9','2026-10-22 09:15'),
('LG202610150005','张同学','学生',NULL,'还款','完成第 1 期还款 ¥333','RP202610001','','2026-10-15 16:42'),
('LG202610190006','王老师','辅导员',1,'公示','发布 SQ202610001 申请公示','SQ202610001','10.0.0.7','2026-10-19 10:05');
