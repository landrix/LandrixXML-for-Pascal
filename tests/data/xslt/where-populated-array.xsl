<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an array whose flattened members make no child (empty, the empty
     sequence, a zero-length string) as the content of an element in
     xsl:where-populated: the element is deemed empty -->
<xsl:template match="/">
  <out>
    <xsl:where-populated>
      <empty><xsl:sequence select="[]"/></empty>
      <member a="2"><xsl:sequence select="[()]"/></member>
      <string><xsl:sequence select="['']"/></string>
      <kept><xsl:sequence select="['k']"/></kept>
    </xsl:where-populated>
  </out>
</xsl:template>
</xsl:stylesheet>
