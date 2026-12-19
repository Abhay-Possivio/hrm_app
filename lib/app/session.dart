/// Role checks on the /accounts/me/ response, the same ones AppRouter.tsx,
/// ProtectedRoute.tsx and the two sidebars use.
extension UserRole on Map<String, dynamic> {
  bool get isSuperuser => this['is_superuser'] == true;
  bool get isCompanyAdmin => this['is_company_admin'] == true;
  bool get isEmployeePortal => this['is_employee_portal'] == true;
  bool get isTeamLead => this['role'] == 'TEAM_LEAD';

  /// The company's main admin: cannot be suspended or changed by other admins.
  bool get isPrimaryAdmin => this['is_primary_admin'] == true;

  /// Payroll is part of the company's plan (employee pay pages are hidden without it).
  bool get payrollModule => this['payroll_module'] == true;

  /// The provider paused payroll: everything can be seen and downloaded, nothing changed.
  bool get payrollSuspended => this['payroll_suspended'] == true;

  /// Signed in with the first password HR gave them (or their employee ID).
  bool get mustChangePassword => this['must_change_password'] == true;

  /// Payroll screens and the employee Salary tab.
  bool get canPayroll => this['can_payroll'] == true;
  bool get canPayrollSettings => this['can_payroll_settings'] == true;

  /// Employee documents: company admins and HR.
  bool get canDocuments => isCompanyAdmin || this['role'] == 'COMPANY_ADMIN' || this['role'] == 'HR';

  String get username => '${this['username'] ?? ''}';

  String get companyName {
    final name = '${this['company_name'] ?? ''}'.trim();
    return name.isEmpty ? 'Workforce' : name;
  }
}