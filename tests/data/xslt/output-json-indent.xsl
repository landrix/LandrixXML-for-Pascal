<?xml version="1.0" encoding="UTF-8"?>
<!-- the json output method with indent="yes": nested arrays and one-entry maps, strings, numbers, booleans, null. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="json" indent="yes"/>
  <xsl:template match="/">
    <xsl:map>
      <xsl:map-entry key="'items'" select="[1, 'two/2', true(), 1.5e0, (), [map{'deep': 'x'}, 'a long string to make the line long enough to break the one-liner rule of the indenter']]"/>
    </xsl:map>
  </xsl:template>
</xsl:stylesheet>
