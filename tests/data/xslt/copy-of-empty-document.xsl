<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- xsl:copy-of: an empty temporary document between two atomic
    values keeps them apart, so no space separates them -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="invoice">
    <xsl:variable name="branch">
      <xsl:if test="@branch"><xsl:value-of select="@branch"/></xsl:if>
    </xsl:variable>
    <o>
      <id><xsl:copy-of select="string(@prefix), $branch, string(@number)"/></id>
      <id><xsl:sequence select="string(@prefix), $branch, string(@number)"/></id>
    </o>
  </xsl:template>
</xsl:stylesheet>
