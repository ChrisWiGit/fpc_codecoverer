(*
 * 01.08.2026
 *)
Program CodeCoverrer;

{$MODE objfpc}{$H+}

Uses
  SysUtils, ucodecoverer;

{$R *.res}

Procedure PrintUsage;
Begin
  WriteLn('Usage: CodeCoverrer <project.lpi> <add|del> [rulefile]');
  WriteLn('  add : add coverage measurement');
  WriteLn('  del : delete coverage measurement');
End;

Function ParseAction(Const ARawAction: String; Out AAction: TCoverageAction): Boolean;
Var
  LAction: String;
Begin
  LAction := LowerCase(Trim(ARawAction));
  Result := True;

  If LAction = 'add' Then
    AAction := caAddMeasurement
  Else If (LAction = 'del') Or (LAction = 'delete') Or (LAction = 'dell') Then
    AAction := caDeleteMeasurement
  Else
    Result := False;
End;

Var
  Coverer: TCodeCoverer;
  ProjectFile: String;
  RuleFile: String;
  Action: TCoverageAction;
Begin
  If ParamCount < 2 Then Begin
    PrintUsage;
    Halt(1);
  End;

  ProjectFile := ParamStr(1);
  If Not SameText(ExtractFileExt(ProjectFile), '.lpi') Then Begin
    WriteLn('Error: first parameter must be a .lpi file.');
    PrintUsage;
    Halt(2);
  End;

  If Not FileExists(ProjectFile) Then Begin
    WriteLn('Error: project file not found: ', ProjectFile);
    Halt(3);
  End;

  If Not ParseAction(ParamStr(2), Action) Then Begin
    WriteLn('Error: unknown action parameter: ', ParamStr(2));
    PrintUsage;
    Halt(4);
  End;

  If ParamCount >= 3 Then
    RuleFile := ParamStr(3)
  Else
    RuleFile := '';

  If (RuleFile <> '') And (Not FileExists(RuleFile)) Then Begin
    WriteLn('Error: rule file not found: ', RuleFile);
    Halt(5);
  End;

  Coverer := TCodeCoverer.Create;
  Try
    If Not Coverer.Execute(ProjectFile, Action, RuleFile) Then
      Halt(6);
  Finally
    Coverer.Free;
  End;

End.

