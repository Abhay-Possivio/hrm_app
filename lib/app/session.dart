/// Role checks on the /accounts/me/ response, the same ones AppRouter.tsx,
/// ProtectedRoute.tsx and the two sidebars use.
extension UserRole on Map<String, dynamic> {
  bool get isSuperuser => this['is_superuser'] == true;
  bool get isCompanyAdmin => this['is_company_admin'] == true;
  bool get isEmployeePortal => this['is_employee_portal'] == true;
  bool get isTeamLead => this['role'] == 'TEAM_LEAD';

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