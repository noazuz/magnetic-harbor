@tool
extends Resource
## Every button shares the approved R26 tactile profile.
@export_group("Натискання")
@export_range(0.90, 1.0, 0.01) var масштаб_натискання := 0.94
@export_range(0.0, 4.0, 0.25, "suffix:пкс") var зсув_натискання := 1.5
@export_range(0.03, 0.15, 0.01, "suffix:с") var час_натискання := 0.06
@export_range(0.0, 1.0, 0.05) var частка_миттєвої_реакції := 0.35
@export_group("Відпускання")
@export_range(0.08, 0.3, 0.01, "suffix:с") var час_відпускання := 0.17
@export_range(0.1, 0.9, 0.05) var частка_відскоку := 0.55
@export_range(1.0, 1.05, 0.001) var масштаб_відскоку := 1.018
@export_range(-2.0, 0.0, 0.1, "suffix:пкс") var зсув_відскоку := -0.6

## A quick tap still displays the complete depressed pose before recoiling.
@export_range(0.0, 0.06, 0.005, "suffix:с") var час_піку_швидкого_натиску := 0.025
