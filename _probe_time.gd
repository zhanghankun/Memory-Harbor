extends SceneTree

func _initialize() -> void:
	var ts := int(Time.get_unix_time_from_system())
	print("PROBE ts=", ts)
	print("PROBE from_unix=", Time.get_datetime_dict_from_unix_time(ts))
	print("PROBE from_system=", Time.get_datetime_dict_from_system())
	print("PROBE tz=", Time.get_time_zone_from_system())
	quit()
