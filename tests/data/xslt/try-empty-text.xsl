<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- a zero-length text node in an element built in xsl:try is no
    content: an attribute may follow -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="/">
    <xsl:variable name="label" as="text()"><xsl:value-of select="Note"/></xsl:variable>
    <xsl:try>
      <td>
        <xsl:sequence select="$label"/>
        <xsl:if test="string($label) eq ''"><xsl:attribute name="class">missing</xsl:attribute></xsl:if>
      </td>
      <xsl:catch><error/></xsl:catch>
    </xsl:try>
  </xsl:template>
</xsl:stylesheet>
