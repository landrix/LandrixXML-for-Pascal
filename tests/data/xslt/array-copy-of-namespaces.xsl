<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- copy-namespaces="no" applies to the nodes xsl:copy-of copies, not to
     the members of an array it selects (the array is passed on as it is) -->
<xsl:template match="/">
  <xsl:variable name="v" as="element()"><a xmlns:q="urn:q" type="q:T"/></xsl:variable>
  <xsl:variable name="w" as="array(*)"><xsl:copy-of select="[$v]" copy-namespaces="no"/></xsl:variable>
  <out>
    <o><xsl:copy-of select="[$v]" copy-namespaces="no"/></o>
    <p><xsl:copy-of select="$v" copy-namespaces="no"/></p>
    <r><xsl:copy-of select="([$v], $v)" copy-namespaces="no"/></r>
    <s><xsl:copy-of select="$w"/></s>
  </out>
</xsl:template>
</xsl:stylesheet>
