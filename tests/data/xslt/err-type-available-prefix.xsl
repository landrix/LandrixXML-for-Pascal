<?xml version="1.0" encoding="UTF-8"?>
<!-- type-available() with a prefix that is not declared: XTDE1428 -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out v="{type-available(concat('p', ':x'))}"/>
  </xsl:template>
</xsl:stylesheet>
