--  The `test` target of `test/Makefile`: run the harness, keep the summary
--  lines of its output and compare them to `expected.out`, ignoring
--  differences in the amount of white space as `diff -b` does.
--
--  Usage: aunit_harness_test <rlocation of harness> <rlocation of expected>

with Ada.Characters.Latin_1;
with Ada.Command_Line;
with Ada.Containers.Indefinite_Vectors;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with GNAT.OS_Lib;

with Runfiles;

procedure AUnit_Harness_Test is

   use Ada.Strings.Unbounded;
   use Ada.Text_IO;

   package String_Vectors is new Ada.Containers.Indefinite_Vectors
     (Index_Type => Positive, Element_Type => String);
   use type String_Vectors.Vector;

   function Is_Space (C : Character) return Boolean;
   --  Whether `C` is white space as far as `diff -b` is concerned.

   function Normalize (Line : String) return String;
   --  `Line` with every run of white space turned into one blank and the
   --  trailing white space dropped.

   function Is_Summary (Line : String) return Boolean;
   --  Whether `Line` matches `^Total|^Success|^Fail|^Unexp`.

   function Read_Lines
     (Path : String; Summary_Only : Boolean) return String_Vectors.Vector;
   --  The normalized lines of the file at `Path`.

   procedure Dump (Title : String; Lines : String_Vectors.Vector);
   --  Print `Lines` under `Title`.

   function Is_Space (C : Character) return Boolean is
   begin
      return C = ' '
        or else C = Ada.Characters.Latin_1.HT
        or else C = Ada.Characters.Latin_1.CR;
   end Is_Space;

   function Normalize (Line : String) return String is
      Result  : Unbounded_String;
      Pending : Boolean := False;
   begin
      for C of Line loop
         if Is_Space (C) then
            Pending := True;
         else
            if Pending then
               Append (Result, ' ');
               Pending := False;
            end if;
            Append (Result, C);
         end if;
      end loop;
      return To_String (Result);
   end Normalize;

   function Is_Summary (Line : String) return Boolean is
      use Ada.Strings.Fixed;
   begin
      return Index (Line, "Total") = Line'First
        or else Index (Line, "Success") = Line'First
        or else Index (Line, "Fail") = Line'First
        or else Index (Line, "Unexp") = Line'First;
   end Is_Summary;

   function Read_Lines
     (Path : String; Summary_Only : Boolean) return String_Vectors.Vector
   is
      File   : File_Type;
      Result : String_Vectors.Vector;
   begin
      Open (File, In_File, Path);
      while not End_Of_File (File) loop
         declare
            Line : constant String := Get_Line (File);
         begin
            if not Summary_Only or else Is_Summary (Line) then
               Result.Append (Normalize (Line));
            end if;
         end;
      end loop;
      Close (File);
      return Result;
   end Read_Lines;

   procedure Dump (Title : String; Lines : String_Vectors.Vector) is
   begin
      Put_Line ("--- " & Title);
      for Line of Lines loop
         Put_Line (Line);
      end loop;
   end Dump;

   R        : constant Runfiles.Context := Runfiles.Create;
   Harness  : constant String :=
     R.Rlocation (Ada.Command_Line.Argument (1));
   Expected : constant String :=
     R.Rlocation (Ada.Command_Line.Argument (2));
   Full_Out : constant String :=
     Ada.Environment_Variables.Value ("TEST_TMPDIR") & "/test.out.full";

   No_Args : GNAT.OS_Lib.Argument_List (1 .. 0);
   Success : Boolean;
   Status  : Integer;
begin
   --  The harness reports through its output only: `test/Makefile` ignores
   --  its exit status as well.
   GNAT.OS_Lib.Spawn
     (Program_Name => Harness,
      Args         => No_Args,
      Output_File  => Full_Out,
      Success      => Success,
      Return_Code  => Status,
      Err_To_Out   => True);

   if not Success then
      Put_Line ("FAILED: could not run " & Harness);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   declare
      Actual : constant String_Vectors.Vector :=
        Read_Lines (Full_Out, Summary_Only => True);
      Wanted : constant String_Vectors.Vector :=
        Read_Lines (Expected, Summary_Only => False);
   begin
      if Actual /= Wanted then
         Dump ("expected.out", Wanted);
         Dump ("test.out", Actual);
         Dump
           ("test.out.full", Read_Lines (Full_Out, Summary_Only => False));
         Put_Line ("FAILED: the summary lines differ from expected.out");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end if;
   end;
end AUnit_Harness_Test;
