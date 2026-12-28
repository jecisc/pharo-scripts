"value: a class of Spec presenter, value: the extent of its window, value: a PNG file. Open it with Toplo without a screen, and draw it in the file.
The picture is made in the loop of the window: from another process, some words can be missing in it.
Answer the application: its `windows` hold the presenter. Close it with `application windows copy do: [ :window | window delete ]`."
[ :presenterClass :extent :picturePath |
	| application window space file picture drawn |
	application := SpApplication new.
	application useBackend: #Toplo.
	application backend host: BlHeadlessHost default.
	SpPresenter disableExtentRememberingDuring: [
		window := (application instantiate: presenterClass) asWindow.
		window initialExtent: extent; open ].
	space := window adapter widgetSpace.
	space settle.
	drawn := Semaphore new.
	space enqueueTask: (BlTaskAction new action: [ [ picture := space root exportAsForm ] ensure: [ drawn signal ] ]).
	space requestPulse.
	drawn wait.
	file := picturePath asFileReference.
	file ensureDelete.
	file binaryWriteStreamDo: [ :stream | PNGReadWriter putForm: picture onStream: stream ].
	application ]
