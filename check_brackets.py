import os

for path in ["lib/features/user/maintenance/add_edit_service_screen.dart", "lib/features/user/reminder/add_edit_reminder_screen.dart"]:
    if not os.path.exists(path):
        continue
    content = open(path, encoding='utf-8').read()
    stack = []
    lines = content.splitlines()
    for idx, line in enumerate(lines, 1):
        for c_idx, char in enumerate(line):
            if char in '({[':
                stack.append((char, idx, c_idx + 1))
            elif char in ')}]':
                if not stack:
                    print(f"{path}:{idx}:{c_idx+1} - Stray closing {char}")
                else:

                    op, op_idx, op_c_idx = stack.pop()
                    expected = {'(': ')', '{': '}', '[': ']'}[op]
                    if expected != char:
                        print(f"{path}:{idx}:{c_idx+1} - Mismatch: opened {op} at {op_idx}:{op_c_idx}, closed with {char}")
    if stack:
        print(f"{path} - Unclosed elements:")
        for op, idx, c_idx in stack:
            print(f"  Unclosed {op} at {idx}:{c_idx}")
    else:
        print(f"{path} - Brackets balanced successfully!")
