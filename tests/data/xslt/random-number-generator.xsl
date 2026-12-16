<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  exclude-result-prefixes="xs map">
  <!-- only properties: the numbers themselves are implementation-dependent -->
  <xsl:variable name="g" as="map(xs:string, item())" select="random-number-generator('seed')"/>
  <xsl:template match="/">
    <out>
      <keys><xsl:value-of select="sort(map:keys($g))"/></keys>
      <range><xsl:value-of select="every $x in ($g?number, $g?next()?number, $g?next()?next()?number) satisfies ($x ge 0 and $x lt 1)"/></range>
      <same><xsl:value-of select="$g?number eq random-number-generator('seed')?number,
        deep-equal($g?permute(1 to 50), random-number-generator('seed')?permute(1 to 50)),
        random-number-generator()?number eq random-number-generator(())?number"/></same>
      <permutation><xsl:value-of select="deep-equal(sort($g?permute(1 to 1000)), 1 to 1000), count($g?permute(())), $g?permute(7)"/></permutation>
      <nodes><xsl:value-of select="count($g?permute(//i) | //i), count($g?permute(//i)), sum($g?permute(//i)/@v)"/></nodes>
      <types><xsl:value-of select="$g?next instance of function() as map(xs:string, item()),
        $g?permute instance of function(item()*) as item()*, function-arity($g?permute), empty(function-name($g?next))"/></types>
      <chain><xsl:value-of select="fold-left(1 to 1000, $g, function($r, $i) { $r?next() })?number lt 1"/></chain>
      <xsl:for-each select="$g?permute(//i)">
        <xsl:sort select="@v" data-type="number"/>
        <i v="{@v}"/>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>
