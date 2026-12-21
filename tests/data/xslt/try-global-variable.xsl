<?xml version="1.0" encoding="UTF-8"?>
<!-- an error of a global variable read inside xsl:try belongs to the
     variable: xsl:catch does not take it -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:param name="zero" select="0"/>
  <xsl:variable name="g" select="1 div $zero"/>
  <xsl:template match="/">
    <out>
      <xsl:try>
        <xsl:value-of select="$g"/>
        <xsl:catch select="'caught'"/>
      </xsl:try>
    </out>
  </xsl:template>
</xsl:stylesheet>
