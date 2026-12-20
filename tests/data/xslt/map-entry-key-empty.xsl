<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map-entry: a key that is no single atomic value (here empty) is XPTY0004. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="m" as="map(*)">
      <xsl:map-entry key="()" select="2"/>
    </xsl:variable>
    <out><xsl:value-of select="count($m)"/></out>
  </xsl:template>
</xsl:stylesheet>
