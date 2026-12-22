<?xml version="1.0" encoding="UTF-8"?>
<!-- stream-available() (XSLT 3.0 18.1.3): the resource can be read up to
     the start tag of its first element (relative to the static base URI);
     a later error does not count -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out missing="{stream-available('_no-such-file.xml')}" xml="{stream-available('_data.xml')}"
        json="{stream-available('_json.json')}" unfinished="{stream-available('_stream-unfinished.xml')}"
        unfinished-doc="{doc-available('_stream-unfinished.xml')}"
        ref="{stream-available#1('_data.xml')}"/>
  </xsl:template>
</xsl:stylesheet>
