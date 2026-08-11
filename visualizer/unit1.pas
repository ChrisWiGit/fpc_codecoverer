(******************************************************************************)
(*                                                                            *)
(* Author      : Uwe Schächterle (Corpsman)                                   *)
(*                                                                            *)
(* This file is part of CodeCoverrer                                          *)
(*                                                                            *)
(*  See the file license.md, located under:                                   *)
(*  https://github.com/PascalCorpsman/Software_Licenses/blob/main/license.md  *)
(*  for details about the license.                                            *)
(*                                                                            *)
(*               It is not allowed to change or remove this text from any     *)
(*               source file of the project.                                  *)
(*                                                                            *)
(******************************************************************************)
Unit Unit1;

{$MODE objfpc}{$H+}

Interface

Uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, TAGraph,
  TASeries, IniFiles, uprojectsettings;

Type

  { TForm1 }

  TForm1 = Class(TForm)
    Button1: TButton;
    Button2: TButton;
    Button3: TButton;
    Chart1: TChart;
    ComboBox1: TComboBox;
    FTraceSeries: TLineSeries;
    Label1: TLabel;
    Memo1: TMemo;
    OpenDialog1: TOpenDialog;
    Procedure Button1Click(Sender: TObject);
    Procedure Button2Click(Sender: TObject);
    Procedure Button3Click(Sender: TObject);
    Procedure Chart1AxisList0MarkToText(Var AText: String; AMark: Double);
    Procedure Chart1AxisList1MarkToText(Var AText: String; AMark: Double);
    Procedure FormShow(Sender: TObject);
  private
    FProjectSettings: TProjectSettings;
    FCurrentFileName: String;
    FCoveredKnownMethods: Array Of Boolean;
    FNotCalledMethods: TStringList;
    FMethodNamesByLevel: TStringList;
    FMethodLevelLookup: TStringList;
    FTraceMismatchCount: Integer;
    FTraceMismatchDetails: TStringList;

    Procedure PopulateMethodComboBox;
    Function GetSelectedRootMethod: String;
    Procedure LoadCVVFile(Const AFileName: String);
    Procedure ShowLoadedDataInMemo(Const AFileName: String);
    Function LoadMethodCallCount(Const AFileName: String): Integer;
    Function FindKnownMethodIndex(Const AUnitName, AMethodName: String): Integer;
    Function GetOrAddMethodLevel(Const AUnitName, AMethodName: String): Integer;
    Procedure PrepareMethodLevelMapping(Const ARootMethodFullName: String);
    Procedure BuildTraceChart(Const AFileName: String; Const ARootMethodFullName: String);
    Procedure BuildCoverageFromCalls(Const AFileName: String; Out ACoveredCount: Integer);
    Constructor Create(TheOwner: TComponent); override;
    Destructor Destroy; override;

  public

  End;

Var
  Form1: TForm1;

Implementation

{$R *.lfm}

{ TForm1 }

Constructor TForm1.Create(TheOwner: TComponent);
Begin
  Inherited Create(TheOwner);
  FProjectSettings := TProjectSettings.Create;
  FCurrentFileName := '';
  FNotCalledMethods := TStringList.Create;
  FMethodNamesByLevel := TStringList.Create;
  FMethodLevelLookup := TStringList.Create;
  FTraceMismatchDetails := TStringList.Create;
  FTraceMismatchCount := 0;
  FMethodLevelLookup.CaseSensitive := False;
  FMethodLevelLookup.NameValueSeparator := '=';


  FTraceSeries.Title := 'Trace';
  FTraceSeries.ShowPoints := False;
  FTraceSeries.LinePen.Width := 3;
  FTraceSeries.LineType := ltStepXY;

  If Chart1.AxisList.Count > 0 Then
    Chart1.AxisList[0].OnMarkToText := @Chart1AxisList0MarkToText;
  If Chart1.AxisList.Count > 1 Then Begin
    Chart1.AxisList[1].OnMarkToText := @Chart1AxisList1MarkToText;
    Chart1.AxisList[1].Marks.LabelFont.Orientation := 300;
  End;

  // Y axis represents discrete method levels, not continuous values.
  Chart1.LeftAxis.Marks.AtDataOnly := True;
  Chart1.LeftAxis.Marks.Format := '0';
  Chart1.LeftAxis.Grid.Visible := True;
  Chart1.LeftAxis.Minors.Clear;
End;

Procedure TForm1.PopulateMethodComboBox;
Var
  i: Integer;
  MethodFullName: String;
Begin
  ComboBox1.Items.BeginUpdate;
  Try
    ComboBox1.Items.Clear;
    For i := 0 To FProjectSettings.GetMethodCount - 1 Do Begin
      MethodFullName := FProjectSettings.GetMethod(i).UnitName + '.' +
        FProjectSettings.GetMethod(i).MethodName;
      ComboBox1.Items.Add(MethodFullName);
    End;

    If ComboBox1.Items.IndexOf('Application.Start') < 0 Then
      ComboBox1.Items.Insert(0, 'Application.Start');
  Finally
    ComboBox1.Items.EndUpdate;
  End;
End;

Function TForm1.GetSelectedRootMethod: String;
Begin
  If (ComboBox1.ItemIndex >= 0) And (ComboBox1.ItemIndex < ComboBox1.Items.Count) Then
    Result := Trim(ComboBox1.Items[ComboBox1.ItemIndex])
  Else
    Result := Trim(ComboBox1.Text);

  If Result = '' Then
    Result := 'Application.Start';
End;

Destructor TForm1.Destroy;
Begin
  FreeAndNil(FMethodLevelLookup);
  FreeAndNil(FMethodNamesByLevel);
  FreeAndNil(FNotCalledMethods);
  FreeAndNil(FTraceMismatchDetails);
  FreeAndNil(FProjectSettings);
  Inherited Destroy;
End;

Procedure TForm1.Chart1AxisList0MarkToText(Var AText: String; AMark: Double);
Var
  LevelIndex: Integer;
Begin
  LevelIndex := Round(AMark);
  If (LevelIndex >= 0) And (LevelIndex < FMethodNamesByLevel.Count) And
    (Abs(AMark - LevelIndex) < 1E-9) Then
    AText := FMethodNamesByLevel[LevelIndex]
  Else
    AText := '';
End;

Procedure TForm1.Chart1AxisList1MarkToText(Var AText: String; AMark: Double);
Begin
  // Keep labels compact to reduce overlap on dense traces.
  AText := FormatFloat('0.###', AMark);
End;

Var
  once: Boolean = true;

Procedure TForm1.FormShow(Sender: TObject);
Begin
  If once Then Begin
    once := false;
    If (ParamCount >= 1) And FileExists(ParamStr(1)) Then Begin
      LoadCVVFile(ParamStr(1));
    End;
  End;
End;

Function TForm1.LoadMethodCallCount(Const AFileName: String): Integer;
Var
  Ini: TIniFile;
Begin
  Result := 0;
  If Not FileExists(AFileName) Then
    Exit;

  Ini := TIniFile.Create(AFileName);
  Try
    Result := Ini.ReadInteger('MethodCalls', 'Count', 0);
    If Result < 0 Then
      Result := 0;
  Finally
    Ini.Free;
  End;
End;

Function TForm1.FindKnownMethodIndex(Const AUnitName, AMethodName: String): Integer;
Var
  i: Integer;
  KnownMethod: TKnownMethod;
Begin
  Result := -1;
  For i := 0 To FProjectSettings.GetMethodCount - 1 Do Begin
    KnownMethod := FProjectSettings.GetMethod(i);
    If (CompareText(KnownMethod.UnitName, AUnitName) = 0) And
      (CompareText(KnownMethod.MethodName, AMethodName) = 0) Then Begin
      Result := i;
      Exit;
    End;
  End;
End;

Procedure TForm1.PrepareMethodLevelMapping(Const ARootMethodFullName: String);
Begin
  FMethodNamesByLevel.Clear;
  FMethodLevelLookup.Clear;

  // Der gewaehlte Root ist immer Level 0 der aktuellen Ansicht.
  FMethodNamesByLevel.Add(ARootMethodFullName);
  FMethodLevelLookup.Values[LowerCase(ARootMethodFullName)] := '0';
End;

Function TForm1.GetOrAddMethodLevel(Const AUnitName, AMethodName: String): Integer;
Var
  FullName: String;
  ExistingValue: String;
Begin
  FullName := AUnitName + '.' + AMethodName;
  ExistingValue := FMethodLevelLookup.Values[LowerCase(FullName)];
  If ExistingValue <> '' Then Begin
    Result := StrToIntDef(ExistingValue, 0);
    Exit;
  End;

  Result := FMethodNamesByLevel.Count;
  FMethodNamesByLevel.Add(FullName);
  FMethodLevelLookup.Values[LowerCase(FullName)] := IntToStr(Result);
End;

Procedure TForm1.BuildTraceChart(Const AFileName: String; Const ARootMethodFullName: String);
Var
  Ini: TIniFile;
  CallCount: Integer;
  i: Integer;
  EventTimeUs: Int64;
  EventTime: Double;
  IsEnterCall: Boolean;
  CallUnitName: String;
  CallMethodName: String;
  CallFullName: String;
  CurrentLevel: Integer;
  TargetLevel: Integer;
  LevelStack: Array Of Integer;
  MethodStack: Array Of String;
  StackCount: Integer;
  LastTime: Double;
  TimeText: String;
  TraceActive: Boolean;
  PlotEvent: Boolean;
  ExpectedFullName: String;

  Procedure AddTraceMismatch(Const AMsg: String);
  Begin
    Inc(FTraceMismatchCount);
    FTraceMismatchDetails.Add(AMsg);
  End;
Begin
  FTraceSeries.Clear;
  PrepareMethodLevelMapping(ARootMethodFullName);
  FTraceMismatchCount := 0;
  FTraceMismatchDetails.Clear;

  If Not FileExists(AFileName) Then
    Exit;

  Ini := TIniFile.Create(AFileName);
  Try
    CallCount := Ini.ReadInteger('MethodCalls', 'Count', 0);
    If CallCount < 0 Then
      CallCount := 0;

    CurrentLevel := 0;
    LastTime := 0;
    StackCount := 0;
    SetLength(LevelStack, 0);
    SetLength(MethodStack, 0);
    TraceActive := False;

    For i := 0 To CallCount - 1 Do Begin
      IsEnterCall := Ini.ReadBool('MethodCalls', 'Call' + IntToStr(i) + 'IsEnter', False);
      TimeText := Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'TimeMicroseconds', '0');
      EventTimeUs := StrToInt64Def(TimeText, 0);
      If EventTimeUs < 0 Then
        EventTimeUs := 0;
      EventTime := EventTimeUs / 1000.0;

      // Fuer die Visualisierung brauchen wir strikt steigende X-Werte,
      // sonst entstehen nur senkrechte Spikes bei gleichen Zeitstempeln.
      If EventTime <= LastTime Then
        EventTime := LastTime + 0.001;

      PlotEvent := False;

      If IsEnterCall Then Begin
        CallUnitName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Unit', ''));
        CallMethodName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Name', ''));

        If (CallUnitName <> '') And (CallMethodName <> '') Then
          CallFullName := CallUnitName + '.' + CallMethodName
        Else
          CallFullName := '';

        If (Not TraceActive) And (CallFullName <> '') And
          (CompareText(CallFullName, ARootMethodFullName) = 0) Then Begin
          TraceActive := True;
          CurrentLevel := 0;
          StackCount := 1;
          SetLength(LevelStack, 1);
          SetLength(MethodStack, 1);
          LevelStack[0] := 0;
          MethodStack[0] := CallFullName;
          FTraceSeries.AddXY(EventTime, CurrentLevel);
          LastTime := EventTime;
          Continue;
        End;

        If Not TraceActive Then
          Continue;

        PlotEvent := True;

        If (CallUnitName = '') Or (CallMethodName = '') Then
          TargetLevel := CurrentLevel
        Else
          TargetLevel := GetOrAddMethodLevel(CallUnitName, CallMethodName);
        CurrentLevel := TargetLevel;

        SetLength(LevelStack, StackCount + 1);
        SetLength(MethodStack, StackCount + 1);
        LevelStack[StackCount] := CurrentLevel;
        MethodStack[StackCount] := CallFullName;
        Inc(StackCount);
      End
      Else If TraceActive Then Begin
        CallUnitName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Unit', ''));
        CallMethodName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Name', ''));
        If (CallUnitName <> '') And (CallMethodName <> '') Then
          CallFullName := CallUnitName + '.' + CallMethodName
        Else
          CallFullName := '';

        If StackCount > 0 Then Begin
          ExpectedFullName := MethodStack[StackCount - 1];
          If ExpectedFullName <> '' Then Begin
            If CallFullName = '' Then
              AddTraceMismatch('Mismatch at event ' + IntToStr(i) +
                ': Leave has no method name, expected ' + ExpectedFullName)
            Else If CompareText(CallFullName, ExpectedFullName) <> 0 Then
              AddTraceMismatch('Mismatch at event ' + IntToStr(i) +
                ': Leave=' + CallFullName + ', expected ' + ExpectedFullName);
          End
          Else If CallFullName <> '' Then
            AddTraceMismatch('Mismatch at event ' + IntToStr(i) +
              ': Leave=' + CallFullName + ', expected unnamed method');
        End
        Else
          AddTraceMismatch('Mismatch at event ' + IntToStr(i) +
            ': Leave without matching Enter');

        // Bei Leave immer den aktuellen Frame entfernen.
        If StackCount > 0 Then
          Dec(StackCount);

        If StackCount > 0 Then
          TargetLevel := LevelStack[StackCount - 1]
        Else
          TargetLevel := 0;
        CurrentLevel := TargetLevel;
        PlotEvent := True;

        If StackCount = 0 Then
          TraceActive := False;
      End;

      If Not PlotEvent Then
        Continue;

      // Im StepXY-Modus erzeugt dieser eine Punkt den gewuenschten
      // horizontalen Verlauf bis EventTime plus vertikalen Levelwechsel.
      FTraceSeries.AddXY(EventTime, CurrentLevel);

      LastTime := EventTime;
    End;

    // Abschliessendes horizontales Segment.
    FTraceSeries.AddXY(LastTime + 0.001, CurrentLevel);

    If TraceActive And (StackCount > 0) Then
      AddTraceMismatch('Trace ended with open stack depth ' + IntToStr(StackCount));
  Finally
    SetLength(MethodStack, 0);
    Ini.Free;
  End;

  Chart1.LeftAxis.Title.Caption := 'Methoden';
  Chart1.BottomAxis.Title.Caption := 'Zeit [ms]';
  Chart1.LeftAxis.Range.UseMin := True;
  Chart1.LeftAxis.Range.UseMax := True;
  Chart1.LeftAxis.Range.Min := 0;
  If FMethodNamesByLevel.Count > 0 Then
    Chart1.LeftAxis.Range.Max := FMethodNamesByLevel.Count - 1
  Else
    Chart1.LeftAxis.Range.Max := 1;

  // Ensure visible marks stay on integer levels only.
  Chart1.LeftAxis.Marks.AtDataOnly := True;
  Chart1.LeftAxis.Marks.Format := '0';
  Chart1.LeftAxis.Grid.Visible := True;
  Chart1.LeftAxis.Minors.Clear;
  Chart1.LeftAxis.Marks.Source := Nil;
  Chart1.Invalidate;
End;

Procedure TForm1.BuildCoverageFromCalls(Const AFileName: String; Out ACoveredCount: Integer);
Var
  Ini: TIniFile;
  i: Integer;
  CallCount: Integer;
  KnownMethodIndex: Integer;
  CallUnitName: String;
  CallMethodName: String;
  IsEnterCall: Boolean;
  KnownMethod: TKnownMethod;
Begin
  ACoveredCount := 0;
  SetLength(FCoveredKnownMethods, FProjectSettings.GetMethodCount);
  For i := 0 To Length(FCoveredKnownMethods) - 1 Do
    FCoveredKnownMethods[i] := False;

  If Not FileExists(AFileName) Then
    Exit;

  Ini := TIniFile.Create(AFileName);
  Try
    CallCount := Ini.ReadInteger('MethodCalls', 'Count', 0);
    If CallCount < 0 Then
      CallCount := 0;

    For i := 0 To CallCount - 1 Do Begin
      IsEnterCall := Ini.ReadBool('MethodCalls', 'Call' + IntToStr(i) + 'IsEnter', False);
      If Not IsEnterCall Then
        Continue;

      CallUnitName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Unit', ''));
      CallMethodName := Trim(Ini.ReadString('MethodCalls', 'Call' + IntToStr(i) + 'Name', ''));
      If (CallUnitName = '') Or (CallMethodName = '') Then
        Continue;

      KnownMethodIndex := FindKnownMethodIndex(CallUnitName, CallMethodName);
      If (KnownMethodIndex >= 0) And (KnownMethodIndex < Length(FCoveredKnownMethods)) Then
        FCoveredKnownMethods[KnownMethodIndex] := True;
    End;
  Finally
    Ini.Free;
  End;

  FNotCalledMethods.Clear;
  For i := 0 To Length(FCoveredKnownMethods) - 1 Do Begin
    If FCoveredKnownMethods[i] Then
      Inc(ACoveredCount)
    Else Begin
      KnownMethod := FProjectSettings.GetMethod(i);
      FNotCalledMethods.Add(KnownMethod.UnitName + '.' + KnownMethod.MethodName);
    End;
  End;
End;

Procedure TForm1.ShowLoadedDataInMemo(Const AFileName: String);
Var
  TotalMethodCount: Integer;
  CoveredMethodCount: Integer;
  MethodCallCount: Integer;
  CoveragePercent: Double;
Begin
  Memo1.Clear;

  TotalMethodCount := FProjectSettings.GetMethodCount;
  BuildCoverageFromCalls(AFileName, CoveredMethodCount);
  MethodCallCount := LoadMethodCallCount(AFileName);

  If TotalMethodCount > 0 Then
    CoveragePercent := (CoveredMethodCount * 100.0) / TotalMethodCount
  Else
    CoveragePercent := 0.0;

  Memo1.Lines.Add('Verfuegbare Methoden: ' + IntToStr(TotalMethodCount));
  Memo1.Lines.Add('Aufgerufene Methoden: ' + IntToStr(CoveredMethodCount));
  Memo1.Lines.Add('Ueberdeckung: ' + FormatFloat('0.00', CoveragePercent) + ' %');
  Memo1.Lines.Add('MethodCall Events: ' + IntToStr(MethodCallCount));
  Memo1.Lines.Add('Nicht aufgerufene Methoden: ' + IntToStr(FNotCalledMethods.Count));
  Memo1.Lines.Add('Trace mismatches: ' + IntToStr(FTraceMismatchCount));

  If FTraceMismatchDetails.Count > 0 Then Begin
    Memo1.Lines.Add('Mismatch details:');
    Memo1.Lines.AddStrings(FTraceMismatchDetails);
  End;

End;

Procedure TForm1.LoadCVVFile(Const AFileName: String);
Begin
  If Trim(AFileName) = '' Then Begin
    ShowMessage('No .ccv file selected.');
    Exit;
  End;

  If Not FileExists(AFileName) Then Begin
    ShowMessage('File not found: ' + AFileName);
    Exit;
  End;

  FCurrentFileName := AFileName;
  FProjectSettings.LoadFromFile(AFileName);
  PopulateMethodComboBox;

  If ComboBox1.Items.IndexOf('Application.Start') >= 0 Then
    ComboBox1.ItemIndex := ComboBox1.Items.IndexOf('Application.Start')
  Else If ComboBox1.Items.Count > 0 Then
    ComboBox1.ItemIndex := 0;

  If (ComboBox1.ItemIndex >= 0) And (ComboBox1.ItemIndex < ComboBox1.Items.Count) Then
    ComboBox1.Text := ComboBox1.Items[ComboBox1.ItemIndex];

  BuildTraceChart(AFileName, GetSelectedRootMethod);
  ShowLoadedDataInMemo(AFileName);
End;

Procedure TForm1.Button1Click(Sender: TObject);
Begin
  If OpenDialog1.Execute Then Begin
    LoadCVVFile(OpenDialog1.FileName);
  End;
End;

Procedure TForm1.Button2Click(Sender: TObject);
Begin
  If Trim(FCurrentFileName) = '' Then Begin
    ShowMessage('Please load a .ccv file first.');
    Exit;
  End;

  BuildTraceChart(FCurrentFileName, GetSelectedRootMethod);
  ShowLoadedDataInMemo(FCurrentFileName);
End;

Procedure TForm1.Button3Click(Sender: TObject);
Var
  CoveredMethodCount: Integer;
  i: Integer;
Begin
  If Trim(FCurrentFileName) = '' Then Begin
    ShowMessage('Please load a .ccv file first.');
    Exit;
  End;

  // Refresh coverage state and rebuild list of methods that were not called.
  BuildCoverageFromCalls(FCurrentFileName, CoveredMethodCount);

  Memo1.Clear;
  If FNotCalledMethods.Count = 0 Then Begin
    Memo1.Lines.Add('No not called methods found.');
    Exit;
  End;

  Memo1.Lines.Add('Not called methods (' + IntToStr(FNotCalledMethods.Count) + '):');
  For i := 0 To FNotCalledMethods.Count - 1 Do
    Memo1.Lines.Add(FNotCalledMethods[i]);
End;

End.

