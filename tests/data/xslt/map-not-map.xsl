<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map: an item of the sequence constructor that is no map is XTTE3375. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="m" as="map(*)">
      <xsl:map>
        <xsl:map-entry key="1" select="'a'"/>
        <xsl:sequence select="[1]"/>
      </xsl:map>
    </xsl:variable>
    <out><xsl:value-of select="$m(1)"/></out>
  </xsl:template>
</xsl:stylesheet>
