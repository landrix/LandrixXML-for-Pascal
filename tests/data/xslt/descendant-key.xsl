<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- //name[@attribute = value], evaluated once per node of another
    list: through an index of the document from the second time on -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:template match="/">
    <o>
      <xsl:for-each select="r/f">
        <f n="{@n}" all="{count(//item[@t = current()/@n])}" below="{count(/r//item[@t = current()/@n])}"
          group="{count(/r/g[2]//item[@t = current()/@n])}" odd="{count(//item[@t = current()/@n][@p = '1'])}"
          after="{count(//item[current()/@n = @t][preceding::item[1]/@p = '1'])}"
          first="{generate-id((//item[@t = current()/@n])[1]) = generate-id(//item[@t = current()/@n][not(preceding::item/@t = current()/@n)])}"
          number="{count(//item[@p = current()/@v])}"/>
      </xsl:for-each>
    </o>
  </xsl:template>
</xsl:stylesheet>
